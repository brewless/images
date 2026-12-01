# syntax=docker/dockerfile:1

# The two images a Brewless build of a Laravel for Rust application needs (BL-406, a trial). Like the
# PHP images they hold no code of Brewless and no secret.
#
#   base     what the application runs on: Debian with certificates, nothing else. The application
#            is one binary that speaks HTTP itself.
#   builder  the Rust toolchain plus the tools a build needs; the build job runs in it
#
#   docker build --platform linux/amd64 -f rust/Dockerfile --target base    -t <registry>/brewless-base:rust .
#   docker build --platform linux/amd64 -f rust/Dockerfile --target builder -t <registry>/brewless-builder:rust1.100 .
#
# Both are Debian trixie: the binary links against the C library of the image it was built in, so the
# one it runs on must not be older.

ARG RUST_VERSION=1.100

FROM debian:trixie-slim AS base

# Certificates for outgoing TLS (the database, object storage, queues), and the time zones.
RUN apt-get update \
    && apt-get upgrade -y --no-install-recommends \
    && apt-get install -y --no-install-recommends ca-certificates tzdata \
    && rm -rf /var/lib/apt/lists/*

COPY --chmod=755 rust/entrypoint.sh /usr/local/bin/brewless-entrypoint

# Serverless containers send traffic to $PORT; logs go to the provider.
ENV PORT=8080 \
    APP_ENV=production \
    APP_DEBUG=false \
    LOG_CHANNEL=stderr

WORKDIR /app
EXPOSE 8080

ENTRYPOINT ["brewless-entrypoint"]
CMD ["web"]

FROM rust:${RUST_VERSION}-trixie AS builder

# Node for the frontend, crane to push the layer, rclone to keep Cargo's cache in a bucket between
# builds. PHP's command line is here because the build script's own helpers (fetching the source,
# sending the built files to the storage zone) are written in it; the application is not built with it.
COPY --from=node:24-slim@sha256:dc26ae92c9fb15cf6b1d63e20f0944b2efe0f115b20e00be48fb23fceb061c54 /usr/local/bin/node /usr/local/bin/node
COPY --from=node:24-slim@sha256:dc26ae92c9fb15cf6b1d63e20f0944b2efe0f115b20e00be48fb23fceb061c54 /usr/local/lib/node_modules /usr/local/lib/node_modules
COPY --from=gcr.io/go-containerregistry/crane:v0.22.1@sha256:1f968817b95790bed063f71175aa6b8ff879fa17064020415f3e18bb6e6a36e1 /ko-app/crane /usr/local/bin/crane
COPY --from=rclone/rclone:1.75.2@sha256:2687085f718d3c628f7fdfb77c52a1d344332aed543110bb88088f2c70d43eb5 /usr/local/bin/rclone /usr/local/bin/rclone

RUN ln -s /usr/local/lib/node_modules/npm/bin/npm-cli.js /usr/local/bin/npm \
    && ln -s /usr/local/lib/node_modules/npm/bin/npx-cli.js /usr/local/bin/npx \
    && apt-get update && apt-get upgrade -y --no-install-recommends \
    && apt-get install -y --no-install-recommends git ca-certificates curl pkg-config libssl-dev php-cli zstd \
    && rm -rf /var/lib/apt/lists/* \
    && rustc --version && cargo --version && node --version && npm --version && crane version && rclone version && php -v

# The build job points Cargo at folders on the job's own disk (CARGO_HOME, CARGO_TARGET_DIR), so what it
# downloads and compiles is in one place to keep between builds.
ENTRYPOINT []
CMD ["sh"]
