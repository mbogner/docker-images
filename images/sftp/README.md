# SFTP

SFTP-only server on Alpine with OpenSSH. Users log in with a password, a public key or both, defined with environment
variables and/or a mounted key folder.

Image tags: `1.0.0` and `latest`. OS packages are upgraded on every build.

## Quick start

```bash
docker run -d --name sftp -p 127.0.0.1:2222:22 \
  -e USER_manuel=change-me \
  -e "KEYS_manuel=$(cat ~/.ssh/id_ed25519.pub)" \
  -v sftp_home:/home -v sftp_keys:/etc/sftp/keys \
  mbopm/sftp:latest

sftp -P 2222 manuel@127.0.0.1                          # key from ~/.ssh is tried first, then the password
sftp -P 2222 -i ~/.ssh/id_ed25519 manuel@127.0.0.1     # a specific key
```

You land in `/data`. In a GUI client (Cyberduck, FileZilla) choose SFTP, server `127.0.0.1`, port `2222`, and either
the password or the private key (in Cyberduck: "SSH Private Key").

## Users

A user exists as soon as their name appears in at least one of these:

| Source                                       | Gives the user                       |
|----------------------------------------------|--------------------------------------|
| `USER_<name>=<password>`                     | password login                       |
| `KEYS_<name>=<key>,<key>,...`                | key login, keys separated by `,`     |
| `/etc/sftp/authorized_keys/<name>/*.pub`     | key login, one key per `.pub` file   |

- A user with a password and keys can log in with either.
- A user without a password (no `USER_<name>`, or an empty one) can only log in with a key.
- A user with neither a password nor a key stops the container with an error.

Names:

- `<name>` is the login name and is case-sensitive: `USER_Alice` and `USER_alice` are two different users. The key
  folder name must match exactly as well. On a case-insensitive host file system (macOS default) `Alice/` and `alice/`
  cannot both exist.
- Allowed: letters, digits, `.`, `_`, `-`, starting with a letter or `_`, at most 32 characters. Names of system
  accounts (e.g. `root`, `sshd`) are rejected.
- The container does not start without at least one user or with an invalid one.

Passwords:

- Must not contain a newline. All other characters are allowed, including `:` and spaces.
- Hashed (SHA-512) at start. sshd runs with an empty environment, so the `USER_*` and `KEYS_*` values do not reach sshd
  or user sessions. They are still visible with `docker inspect`, like any container environment.

Public keys:

- Format: one `authorized_keys` line per key, e.g. `ssh-ed25519 AAAA... manuel@laptop`. Every key is checked at start,
  an invalid key stops the container.
- `KEYS_<name>`: because `,` separates keys, key options that contain a comma (e.g. `from="a,b"`) cannot be used here.
  Use a `.pub` file for those.
- Key folder: mount a directory to `/etc/sftp/authorized_keys` (read-only is fine) with one sub-folder per user. Each
  `*.pub` file must contain exactly one key, so you can copy `~/.ssh/id_ed25519.pub` in as is, and remove a key by
  deleting its file. Files without the `.pub` ending are ignored. Every sub-folder defines a user.

  ```
  authorized_keys/
    manuel/
      laptop.pub
      desktop.pub
  ```

- Keys from both sources are merged. The result is copied into a root-owned file outside the chroot, so users cannot
  see or change their keys, and host file ownership of the mount does not matter.
- Key changes take effect on the next container start.

Changing users:

- Users are set up on every container start. Adding, removing or changing a user, password or key needs a restart
  (`docker restart`) for the key folder, or a re-created container (`docker compose up -d`, `docker rm` + `docker run`)
  for environment variables, since Docker fixes the environment when the container is created.
- A removed user can no longer log in. Their files in `/home/<name>/data` stay on the volume. If the user comes back,
  they get the same UID and their files again.

## Files

Each user is chrooted to `/home/<name>` and starts in `/home/<name>/data`, the only directory they can write to. Users
cannot see other users or the rest of the filesystem.

```
/home/<name>         root:root 755   (chroot, not writable by the user)
/home/<name>/data    <name>    700   (the user's files)
```

Mount `/home` (or each `/home/<name>/data`) as a volume to keep the files. When the container is re-created, a user
whose `data` dir already exists gets the UID that owns it, so file ownership stays stable. A new user gets a UID above
all existing users and data dirs, so it never owns files left behind by a removed user.

On every start the container sets the owner of each `data` dir to its user and the mode to `700`. With a bind mount
(e.g. `./manuel:/home/manuel/data`) this changes the owner of that host directory to the user's UID (1000 and up). Use
a named volume if that is a problem.

## Access

- Port 22, password and public key authentication.
- SFTP only: shell, port forwarding, agent and X11 forwarding are disabled.
- After several failed logins, OpenSSH blocks the client's IP for a short time (`PerSourcePenalties`). Clients behind
  the same NAT share that block.

## Host keys

The server uses the host keys `ssh_host_ed25519_key`, `ssh_host_ecdsa_key` and `ssh_host_rsa_key` from
`/etc/sftp/keys`. All three types are offered because some clients (e.g. Cyberduck) accept only the type they saved for
that host before.

- **Generated (default):** missing keys are generated on start. Mount a volume on `/etc/sftp/keys`, or clients see a new
  host key after the container is re-created.
- **Your own keys:** mount a directory with your key files. Read-only works. Missing types are then not generated but
  disabled, and at least one key must be there. Writable: missing types are generated into your directory.

Create your own keys once with:

```bash
mkdir host_keys
for t in ed25519 ecdsa rsa; do ssh-keygen -q -t "$t" -N '' -f "host_keys/ssh_host_${t}_key"; done
```

## Container

- `tini` runs as PID 1 and forwards signals to sshd, so Ctrl+C and `docker stop` stop the container right away.
- The health check passes while sshd listens on port 22.
- Server log goes to `docker logs`, including logins and failed key negotiations.

## Docker Compose

```yaml
services:
  sftp:
    image: mbopm/sftp:latest
    environment:
      USER_Alice: change-me                          # password only
      USER_bob.smith: change-me-too                  # password, plus keys from authorized_keys/bob.smith/
      KEYS_carol: "ssh-ed25519 AAAA... carol@laptop" # key only
    ports:
      - "2222:22"
    volumes:
      - sftp_home:/home
      - ./host_keys:/etc/sftp/keys:ro                # own host keys, or a named volume to generate them
      - ./authorized_keys:/etc/sftp/authorized_keys:ro

volumes:
  sftp_home:
```

Directory next to the compose file, for the example above:

```
host_keys/                 # created with the ssh-keygen loop from "Host keys"
authorized_keys/
  bob.smith/
    laptop.pub
```

```bash
sftp -P 2222 Alice@localhost
```

`"2222:22"` publishes the port on all host interfaces. Use `"127.0.0.1:2222:22"` to allow local connections only.

If you publish the port only on IPv4 (e.g. `127.0.0.1:2222:22`), connect to `127.0.0.1`. `localhost` may resolve to
the IPv6 address `::1` first and get "connection refused".

## Local test

`build-local.sh` builds `mbopm/sftp:test` and runs it in the foreground with user `test1` (password `test1`) on
`127.0.0.1:2222`:

```bash
./build-local.sh
sftp -P 2222 test1@127.0.0.1
```

----------

- docker hub: https://hub.docker.com/repository/docker/mbopm/sftp
- git: https://github.com/mbogner/docker-images
