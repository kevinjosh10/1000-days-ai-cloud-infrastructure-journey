# syntax=docker/dockerfile:1

ARG ALPINE_VERSION=3.22
ARG NGINX_VERSION=1.28.0

FROM alpine:${ALPINE_VERSION} AS builder

ARG NGINX_VERSION
ARG NGINX_SHA256

RUN apk add --no-cache \
    build-base \
    linux-headers \
    pcre2-dev \
    zlib-dev \
    openssl-dev \
    curl \
    tar

WORKDIR /build

RUN test -n "${NGINX_SHA256}" \
    && curl -fsSLo nginx.tar.gz \
       "https://nginx.org/download/nginx-${NGINX_VERSION}.tar.gz" \
    && echo "${NGINX_SHA256}  nginx.tar.gz" | sha256sum -c -

RUN tar -xzf nginx.tar.gz

WORKDIR /build/nginx-${NGINX_VERSION}

RUN ./configure \
    --prefix=/etc/nginx \
    --sbin-path=/usr/sbin/nginx \
    --conf-path=/etc/nginx/nginx.conf \
    --modules-path=/usr/lib/nginx/modules \
    --error-log-path=/dev/stderr \
    --http-log-path=/dev/stdout \
    --pid-path=/tmp/nginx.pid \
    --lock-path=/tmp/nginx.lock \
    --with-http_ssl_module \
    --without-http_autoindex_module \
    --without-http_ssi_module \
    --without-http_userid_module \
    --without-http_auth_basic_module \
    --without-http_geo_module \
    && make \
    && make install DESTDIR=/out

FROM alpine:${ALPINE_VERSION}

RUN apk add --no-cache \
    pcre2 \
    zlib \
    openssl \
    && addgroup -S nginx \
    && adduser -S -D -H -G nginx nginx

COPY --from=builder /out/usr/sbin/nginx /usr/sbin/nginx
COPY --from=builder /out/etc/nginx/mime.types /etc/nginx/mime.types
COPY nginx.conf /etc/nginx/nginx.conf

RUN mkdir -p /tmp/client_temp /tmp/proxy_temp \
    && chown -R nginx:nginx /tmp/client_temp /tmp/proxy_temp \
    && chmod 755 /usr/sbin/nginx

USER nginx

EXPOSE 8080

STOPSIGNAL SIGQUIT

ENTRYPOINT ["/usr/sbin/nginx"]
CMD ["-g", "daemon off;"]
