FROM alpine:3 AS unzip
ENV HIVEMQ_VERSION=2026.5 \
    RBAC_VERSION=4.6.20

COPY hivemq-ce.zip /tmp/hivemq-ce.zip
RUN mkdir -p /out/hivemq && \
    unzip -q /tmp/hivemq-ce.zip -d /out/hivemq && \
    mv /out/hivemq/hivemq-ce-$HIVEMQ_VERSION /out/hivemq/hivemq &&\
    chmod +x /out/hivemq/hivemq/bin/run.sh &&\
    rm -r /out/hivemq/hivemq/extensions/hivemq-allow-all-extension

COPY hivemq-file-rbac-extension.zip /tmp/hivemq-file-rbac-extension.zip
RUN mkdir -p /out/rbac && \
    unzip -q /tmp/hivemq-file-rbac-extension.zip -d /out/rbac

FROM mbopm/corretto:jre-lts-alpine
ENV HIVEMQ_VERSION=2026.5 \
    RBAC_VERSION=4.6.20

COPY --from=unzip /out/hivemq/hivemq/ hivemq/
COPY config.xml hivemq/conf/

COPY --from=unzip /out/rbac/hivemq-file-rbac-extension/ \
    hivemq/extensions/hivemq-file-rbac-extension/

COPY credentials.xml \
    hivemq/extensions/hivemq-file-rbac-extension/conf/credentials.xml.template

COPY entrypoint.sh /usr/local/bin/entrypoint.sh

USER root

RUN apk add --no-cache libstdc++ bash && \
    chmod 755 /usr/local/bin/entrypoint.sh && \
    chown -R application:application hivemq && \
    chmod 700 hivemq

USER application

ENTRYPOINT ["/usr/local/bin/entrypoint.sh"]
CMD ["/home/application/hivemq/bin/run.sh"]
