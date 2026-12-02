# syntax=docker/dockerfile:1

# The two images a Brewless build of a Laravel for Go application needs (BL-448, a trial). Like the
# PHP and Rust images they hold no code of Brewless and no secret.
#
#   base     what the application runs on: no shell, no package manager, no C library. A Laravel for
#            Go application is one static binary (CGO_ENABLED=0: its PostgreSQL, MySQL and SQLite
#            drivers are written in Go) that speaks HTTP itself, so it needs the certificates, the
#            time zones and a user, and nothing else. What we learned with Rust (BL-418): every
#            finding of a scan of a Debian base was in a package the application never calls.
#   builder  the Go toolchain plus the tools a build needs; the build job runs in it
#
#   docker build --platform linux/amd64 -f go/Dockerfile --target base    -t <registry>/brewless-base:go .
#   docker build --platform linux/amd64 -f go/Dockerfile --target builder -t <registry>/brewless-builder:go1.27 .
#
# The Go version is in the builder's tag, as the Rust version is in rust1.100: Laravel for Go asks for
# a minimum (go 1.27 in its go.mod), and a new Go release is never taken by itself.



# The entrypoint is a small static program, and www-data (33), the user the build sets, is added to
# the two files that name users.
FROM golang:1.27-trixie@sha256:0265811751813d84b20ece57dc7af6c2f9832595c5e8dc3d138f05aca9f9bf28 AS entrypoint
COPY go/entrypoint.go /src/entrypoint.go
RUN cd /src && CGO_ENABLED=0 go build -trimpath -ldflags "-s -w" -o /brewless-entrypoint entrypoint.go \
    && mkdir /etc-bare \
    && printf '%s\n' 'root:x:0:0:root:/root:/sbin/nologin' 'www-data:x:33:33:www-data:/app:/sbin/nologin' 'nobody:x:65534:65534:nobody:/nonexistent:/sbin/nologin' 'nonroot:x:65532:65532:nonroot:/home/nonroot:/sbin/nologin' > /etc-bare/passwd \
    && printf '%s\n' 'root:x:0:' 'www-data:x:33:' 'nobody:x:65534:' 'nonroot:x:65532:' > /etc-bare/group

# Certificates for outgoing TLS (the database, object storage, queues) and the time zones are in it.
FROM gcr.io/distroless/static-debian13@sha256:4c2cd1dee442c9a99924a378c7c126fac8fef14771579ef567c3f2bdd7a5122a AS base

COPY --from=entrypoint /brewless-entrypoint /usr/local/bin/brewless-entrypoint
COPY --from=entrypoint /etc-bare/passwd /etc-bare/group /etc/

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

FROM golang:1.27-trixie@sha256:0265811751813d84b20ece57dc7af6c2f9832595c5e8dc3d138f05aca9f9bf28 AS builder

# Node for the frontend, crane to push the layer, rclone to keep Go's caches in a bucket between
# builds. PHP's command line is here because the build script's own helpers (fetching the source,
# sending the built files to the storage zone) are written in it; the application is not built with it.
COPY --from=node:24-slim@sha256:f3690d9da7fcdea20facb2f14f08cbd0f6e442164d8b4bae44f11e850597b48f /usr/local/bin/node /usr/local/bin/node
COPY --from=node:24-slim@sha256:f3690d9da7fcdea20facb2f14f08cbd0f6e442164d8b4bae44f11e850597b48f /usr/local/lib/node_modules /usr/local/lib/node_modules
COPY --from=gcr.io/go-containerregistry/crane:v0.22.1@sha256:1f968817b95790bed063f71175aa6b8ff879fa17064020415f3e18bb6e6a36e1 /ko-app/crane /usr/local/bin/crane
COPY --from=rclone/rclone:1.76.0@sha256:7cbeec24a44f206067597c0368be4de90ae19a64d5113c7d1938bd737a81e466 /usr/local/bin/rclone /usr/local/bin/rclone

RUN ln -s /usr/local/lib/node_modules/npm/bin/npm-cli.js /usr/local/bin/npm \
    && ln -s /usr/local/lib/node_modules/npm/bin/npx-cli.js /usr/local/bin/npx \
    && apt-get update && apt-get upgrade -y --no-install-recommends \
    && apt-get install -y --no-install-recommends git ca-certificates curl php-cli zstd \
    && rm -rf /var/lib/apt/lists/* \
    && go version && node --version && npm --version && crane version && rclone version && php -v

# A static binary by default; the build job points GOMODCACHE and GOCACHE at folders on the job's own
# disk, so what Go downloads and compiles is in one place to keep between builds.
ENV CGO_ENABLED=0 \
    GOFLAGS=-trimpath \
    GOTOOLCHAIN=local

ENTRYPOINT []
CMD ["sh"]
