ARG YAPI_VERSION=v1.9.3

FROM node:14-bullseye-slim AS builder

ARG YAPI_VERSION

RUN apt-get update \
    && apt-get install -y --no-install-recommends ca-certificates curl python3 make g++ \
    && rm -rf /var/lib/apt/lists/*

WORKDIR /opt/yapi

RUN curl -fsSL "https://codeload.github.com/YMFE/yapi/tar.gz/refs/tags/${YAPI_VERSION}" -o /tmp/yapi.tar.gz \
    && tar -xzf /tmp/yapi.tar.gz --strip-components=1 -C /opt/yapi \
    && rm /tmp/yapi.tar.gz \
    && npm install --production --unsafe-perm \
    && npm cache clean --force

COPY docker/entrypoint.sh /usr/local/bin/yapi-entrypoint
COPY docker/render-config.js /usr/local/bin/render-config.js
COPY docker/admin-management.js /usr/local/bin/admin-management.js

RUN chmod +x /usr/local/bin/yapi-entrypoint

FROM node:14-bullseye-slim

ARG YAPI_VERSION

ENV NODE_ENV=production \
    YAPI_HOME=/opt/yapi \
    YAPI_DATA_DIR=/data/yapi \
    YAPI_AUTO_INIT=true \
    YAPI_PORT=3000 \
    YAPI_VERSION=${YAPI_VERSION}

WORKDIR /opt/yapi

COPY --from=builder /opt/yapi /opt/yapi
COPY --from=builder /usr/local/bin/yapi-entrypoint /usr/local/bin/yapi-entrypoint
COPY --from=builder /usr/local/bin/render-config.js /usr/local/bin/render-config.js
COPY --from=builder /usr/local/bin/admin-management.js /usr/local/bin/admin-management.js

RUN mkdir -p /data/yapi

VOLUME ["/data/yapi"]

EXPOSE 3000

ENTRYPOINT ["yapi-entrypoint"]
CMD ["start"]
