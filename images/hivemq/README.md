# HiveMQ

[HiveMQ Community Edition](https://github.com/hivemq/hivemq-community-edition) MQTT broker on
`mbopm/corretto:jre-lts-alpine`, secured with the
[HiveMQ File RBAC extension](https://github.com/hivemq/hivemq-file-rbac-extension).

Image tag = HiveMQ CE version, e.g. `2026.5`, plus `latest`.

## Authentication

The `hivemq-allow-all-extension` is removed, so anonymous clients cannot connect. The File RBAC extension defines one
user:

- username: `superuser`
- password: value of `SU_PASSWORD` (required, the container does not start without it)
- permissions: publish and subscribe on all topics (`#`)

On every start the entrypoint hashes `SU_PASSWORD` and writes it to
`hivemq/extensions/hivemq-file-rbac-extension/conf/credentials.xml`. The plain password is not stored in the image or
on disk.

## Ports

| Port | Protocol                       |
|------|--------------------------------|
| 1883 | MQTT over TCP                  |
| 1884 | MQTT over WebSocket, path `/mqtt` |

TLS is not enabled. To use TLS, put the broker behind a TLS proxy, or mount your own `config.xml` to
`/home/application/hivemq/conf/config.xml` with the TLS listeners from the commented-out section in this repo's
`config.xml`.

Anonymous usage statistics are disabled.

## Paths

HiveMQ lives in `/home/application/hivemq` and runs as user `application` (UID/GID 1000).

- `/home/application/hivemq/data`: persistent data (sessions, retained messages, queued messages)
- `/home/application/hivemq/log`: log files

Mount a volume on `data` to keep sessions and retained messages across container restarts. A bind mount must be
writable by UID 1000.

## Docker Compose

```yaml
services:
  hivemq:
    image: mbopm/hivemq:latest
    environment:
      SU_PASSWORD: change-me
    ports:
      - "127.0.0.1:1883:1883"
      - "127.0.0.1:1884:1884"
    volumes:
      - hivemq_data:/home/application/hivemq/data:rw

volumes:
  hivemq_data:
```

Test with MQTT Explorer or `mosquitto_sub`:

```bash
mosquitto_sub -h localhost -p 1883 -u superuser -P change-me -t '#' -v
```

## Build

`build-hivemq.sh` downloads the HiveMQ CE and File RBAC extension zips into `downloads/`, then builds and pushes. Both
versions are pinned in the build script and in the `Dockerfile` (`HIVEMQ_VERSION`, `RBAC_VERSION`). Update both places
together.

----------

- docker hub: https://hub.docker.com/r/mbopm/hivemq
- git: https://github.com/mbogner/docker-images
