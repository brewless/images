# syntax=docker/dockerfile:1

# The two images a Brewless build of a Laravel for Rust application needs (BL-406, a trial). Like the
# PHP images they hold no code of Brewless and no secret.
#
#   base       what the application runs on: Debian with certificates, nothing else. The application
#              is one binary that speaks HTTP itself.
#   base-bare  a trial (BL-418): the same without Debian's userland, on a distroless image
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

# The build sets this user on every release as well; said here too, so the image never runs as root
# when something starts it as it is.
USER www-data

ENTRYPOINT ["brewless-entrypoint"]
CMD ["web"]

# A trial (BL-418): the same base without Debian's userland. A Laravel for Rust application is one
# binary that brings its own TLS and its own SQLite, so of the 80 packages of trixie-slim it uses the C
# library and the certificates. Every finding of a scan of `base` on 2 December 2026 (13 CVEs, none
# with a fix) was in a package the application never calls. This image has no shell and no package
# manager: the entrypoint is a small program, compiled here, and www-data (33), the user the build
# sets, is added to the two files that name users.
FROM rust:${RUST_VERSION}-trixie AS entrypoint
COPY rust/entrypoint.rs /entrypoint.rs
RUN rustc --edition 2024 -C opt-level=s -C panic=abort -C strip=symbols -o /brewless-entrypoint /entrypoint.rs \
    && mkdir /etc-bare \
    && printf '%s\n' 'root:x:0:0:root:/root:/sbin/nologin' 'www-data:x:33:33:www-data:/app:/sbin/nologin' 'nobody:x:65534:65534:nobody:/nonexistent:/sbin/nologin' 'nonroot:x:65532:65532:nonroot:/home/nonroot:/sbin/nologin' > /etc-bare/passwd \
    && printf '%s\n' 'root:x:0:' 'www-data:x:33:' 'nobody:x:65534:' 'nonroot:x:65532:' > /etc-bare/group

FROM gcr.io/distroless/cc-debian13@sha256:e8343d4a7da8bb210df0c3ea29de38bbadbba6c773bed0cd8bde506fca3a5c44 AS base-bare

COPY --from=entrypoint /brewless-entrypoint /usr/local/bin/brewless-entrypoint
COPY --from=entrypoint /etc-bare/passwd /etc-bare/group /etc/

ENV PORT=8080 \
    APP_ENV=production \
    APP_DEBUG=false \
    LOG_CHANNEL=stderr

WORKDIR /app
EXPOSE 8080

# The build sets this user on every release as well; said here too, so the image never runs as root
# when something starts it as it is.
USER www-data

ENTRYPOINT ["brewless-entrypoint"]
CMD ["web"]

FROM rust:${RUST_VERSION}-trixie AS builder

# Node for the frontend, crane to push the layer, rclone to keep Cargo's cache in a bucket between
# builds. PHP's command line is here because the build script's own helpers (fetching the source,
# sending the built files to the storage zone) are written in it; the application is not built with it.
COPY --from=node:24-slim@sha256:f3690d9da7fcdea20facb2f14f08cbd0f6e442164d8b4bae44f11e850597b48f /usr/local/bin/node /usr/local/bin/node
COPY --from=node:24-slim@sha256:f3690d9da7fcdea20facb2f14f08cbd0f6e442164d8b4bae44f11e850597b48f /usr/local/lib/node_modules /usr/local/lib/node_modules
COPY --from=gcr.io/go-containerregistry/crane:v0.22.1@sha256:1f968817b95790bed063f71175aa6b8ff879fa17064020415f3e18bb6e6a36e1 /ko-app/crane /usr/local/bin/crane
COPY --from=rclone/rclone:1.76.0@sha256:7cbeec24a44f206067597c0368be4de90ae19a64d5113c7d1938bd737a81e466 /usr/local/bin/rclone /usr/local/bin/rclone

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
