#!/bin/sh
# Creates one sftp user per name found in USER_<name>=<password>, KEYS_<name>=<key>,... or /etc/sftp/authorized_keys/<name>/.
# Without a password (no or empty USER_<name>) the user can only log in with a key.
# <name> is case-sensitive and becomes the login name, files go to /home/<name>/data.
# Public keys come from KEYS_<name> (comma-separated) and /etc/sftp/authorized_keys/<name>/*.pub (one key per file).
set -eu

HOST_KEYS_DIR=/etc/sftp/keys              # host keys, volume
USER_KEYS_DIR=/etc/sftp/authorized_keys   # optional mount: <name>/*.pub, one key per file
AUTH_KEYS_DIR=/etc/ssh/authorized_keys    # what sshd reads (AuthorizedKeysFile), rebuilt on every start

fail() { echo "entrypoint: $*" >&2; exit 1; }

# Host keys: generate missing ones once, keep them in the volume so clients see the same key after re-creation.
# Own keys can be mounted there. On a read-only mount, missing types are not generated and sshd skips them.
host_keys=0
# test -w is always true for root, even on a read-only mount, so probe with a real write.
host_keys_writable=false
if touch "$HOST_KEYS_DIR/.write-test" 2>/dev/null; then rm -f "$HOST_KEYS_DIR/.write-test"; host_keys_writable=true; fi
for type in ed25519 ecdsa rsa; do
    f="$HOST_KEYS_DIR/ssh_host_${type}_key"
    if [ ! -f "$f" ]; then
        if $host_keys_writable; then
            ssh-keygen -q -t "$type" -N '' -f "$f"
        else
            echo "entrypoint: $HOST_KEYS_DIR is read-only and has no $(basename "$f"), $type host key disabled" >&2
            continue
        fi
    fi
    host_keys=$((host_keys + 1))
done
[ "$host_keys" -gt 0 ] || fail "no host key in read-only $HOST_KEYS_DIR, mount at least one ssh_host_<type>_key"

# /home is a parent of every chroot dir, so it must be owned by root and not writable by anyone else.
chown root:root /home
chmod 755 /home

# sshd (StrictModes) only accepts key files and dirs owned by root or the user and not writable by others. Mounted
# files usually belong to the host user, so the keys are copied into a root-owned dir instead of being read in place.
rm -rf "$AUTH_KEYS_DIR"
mkdir -m 755 "$AUTH_KEYS_DIR"
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT

# awk reads the names from ENVIRON, so values with newlines cannot fake extra entries.
env_names() { awk -v p="$1" 'BEGIN { for (k in ENVIRON) if (index(k, p) == 1) print substr(k, length(p) + 1) }' | sort; }
env_value() { awk -v k="$1" 'BEGIN { printf "%s", ENVIRON[k] }'; }

# A user is defined by USER_<name>, KEYS_<name> or a dir <USER_KEYS_DIR>/<name>. Without a password: key login only.
NAMES=$( {
    env_names USER_
    env_names KEYS_
    if [ -d "$USER_KEYS_DIR" ]; then
        for d in "$USER_KEYS_DIR"/*/; do [ -d "$d" ] && basename "$d"; done
    fi
} | sort -u)
[ -n "$NAMES" ] || fail "no users defined, set USER_<name>=<password>, KEYS_<name>=<key> or mount $USER_KEYS_DIR/<name>/*.pub"

while IFS= read -r name; do
    printf '%s' "$name" | grep -Eq '^[A-Za-z_][A-Za-z0-9._-]{0,31}$' \
        || fail "invalid user name '$name' (from USER_, KEYS_ or $USER_KEYS_DIR): use letters, digits, . _ -, start with a letter or _, max 32 chars"

    password=$(env_value "USER_$name")
    case "$password" in *"
"*) fail "USER_$name: password must not contain a newline" ;; esac

    # Public keys: KEYS_<name> split at "," and every <USER_KEYS_DIR>/<name>/*.pub (exactly one key per file).
    : > "$TMP/keys"
    env_value "KEYS_$name" | awk 'BEGIN { RS = "," } { gsub(/^[ \t\r\n]+|[ \t\r\n]+$/, ""); if ($0 != "") print }' \
        >> "$TMP/keys"
    if [ -d "$USER_KEYS_DIR/$name" ]; then
        for f in "$USER_KEYS_DIR/$name"/*.pub; do
            [ -f "$f" ] || continue
            lines=$(tr -d '\r' < "$f" | awk 'NF && $1 !~ /^#/')
            [ "$(printf '%s' "$lines" | grep -c '')" = "1" ] || fail "$f must contain exactly one public key"
            printf '%s\n' "$lines" >> "$TMP/keys"
        done
    fi
    key_count=0
    while IFS= read -r key; do
        printf '%s\n' "$key" > "$TMP/key"
        ssh-keygen -l -f "$TMP/key" >/dev/null 2>&1 || fail "user $name: invalid public key '$(printf '%.50s' "$key")...'"
        key_count=$((key_count + 1))
    done < "$TMP/keys"

    [ -n "$password" ] || [ "$key_count" -gt 0 ] || fail "user $name has neither a password (USER_$name) nor public keys (KEYS_$name, $USER_KEYS_DIR/$name/*.pub)"

    home="/home/$name"
    if id "$name" >/dev/null 2>&1; then
        # Exists from an earlier start of this container (docker restart). Refuse system accounts like root or sshd.
        id -nG "$name" | grep -qw sftpusers || fail "user name '$name' is a system account"
    else
        # Keep the owner of an existing data dir (volume), so file ownership stays stable across re-creation.
        # A new user gets a UID above all users and all data dirs, so it never owns files of a removed user.
        uid=""
        [ -d "$home/data" ] && uid=$(stat -c %u "$home/data")
        if [ -z "$uid" ] || [ "$uid" = "0" ]; then
            uid=$( { awk -F: '{ print $3 }' /etc/passwd; stat -c %u /home/*/data 2>/dev/null; echo 999; } \
                | awk '$1 >= 999 && $1 < 60000 && $1 > max { max = $1 } END { print max + 1 }')
        fi
        adduser -D -H -h "$home" -s /sbin/nologin -G sftpusers -u "$uid" "$name"
    fi

    if [ -n "$password" ]; then
        printf '%s:%s\n' "$name" "$password" | chpasswd -c sha512 >/dev/null
        login="password"
    else
        # "*" matches no password but keeps the account unlocked. "!" (locked) would make sshd reject keys as well.
        printf '%s:*\n' "$name" | chpasswd -e >/dev/null
        login="key only"
    fi
    if [ "$key_count" -gt 0 ]; then
        cp "$TMP/keys" "$AUTH_KEYS_DIR/$name"
        chmod 644 "$AUTH_KEYS_DIR/$name"
        [ -n "$password" ] && login="password or key"
    fi

    # sshd requires the chroot dir and its parents to be root-owned and not writable by others.
    mkdir -p "$home/data"
    chown root:root "$home"
    chmod 755 "$home"
    chown "$name:sftpusers" "$home/data"
    chmod 700 "$home/data"
    echo "entrypoint: user $name ready (data $home/data, login: $login, keys: $key_count)"
done <<EOF
$NAMES
EOF

rm -rf "$TMP"
trap - EXIT

# Start sshd with an empty environment, so the passwords in USER_* do not reach sshd or its sessions.
exec env -i PATH="$PATH" "$@"
