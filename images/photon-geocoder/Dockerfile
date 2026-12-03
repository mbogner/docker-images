FROM mbopm/corretto:jre-lts-alpine
LABEL org.opencontainers.image.authors="outrage_breath.0t@icloud.com"

# base image sets workdir to /home/application
COPY photon.jar .

EXPOSE 2322/tcp
ENTRYPOINT ["java", "-jar", "photon.jar"]
# photon listens on 127.0.0.1 by default, which is unreachable through a published port.
CMD ["serve", "-listen-ip", "0.0.0.0"]

HEALTHCHECK \
    --interval=10s \
    --timeout=2s \
    --start-period=10s \
    --retries=6 \
    CMD nc -z 127.0.0.1 2322 || exit 1
