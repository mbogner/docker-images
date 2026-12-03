# https://hub.docker.com/_/alpine
FROM alpine:3
LABEL org.opencontainers.image.authors="outrage_breath.0t@icloud.com"

# sshd needs root: it switches to each user after login. Users only get internal-sftp, chrooted to their home.
# tini is PID 1 and forwards signals: sshd as PID 1 ignores SIGINT, so Ctrl+C would not stop the container.
RUN apk upgrade --no-cache \
 && apk add --no-cache openssh-server tini \
 && addgroup sftpusers \
 && mkdir -p /etc/sftp/keys \
 && rm -f /etc/ssh/ssh_host_*

COPY sshd_config /etc/ssh/sshd_config
COPY entrypoint.sh /usr/local/bin/entrypoint.sh
RUN chmod 755 /usr/local/bin/entrypoint.sh

# Host keys live here, mount a volume to keep them across container re-creation.
VOLUME /etc/sftp/keys
EXPOSE 22/tcp

HEALTHCHECK --interval=10s --timeout=3s --retries=3 CMD netstat -tln | grep -q ':22 ' || exit 1

ENTRYPOINT ["/sbin/tini", "--", "/usr/local/bin/entrypoint.sh"]
CMD ["/usr/sbin/sshd", "-D", "-e"]
