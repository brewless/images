#!/bin/sh
# Prepares an application's start at build time (builder image only).
#
#   brewless-opcache-prefill <layer>
#
# <layer>/app is the application as it goes into its image. Two things are done for it:
#
#   - Laravel's events are discovered and cached (`event:cache`), which needs no environment, as
#     on Laravel Vapor. An application whose providers need a database or a secret to boot is
#     left as it is.
#   - OPcache's file cache is filled, so a container that starts cold reads compiled code instead
#     of parsing it. OPcache keys the cache by a file's full path, so the application is moved to
#     /app, where it will run, and back. It only reads a cache written by the same server, so the
#     web server's part is written by FrankenPHP itself (every file), and the command line's by
#     the artisan commands a container starts with. The cache goes to bootstrap/cache/opcache,
#     which the containers can write to: a file compiled later (a view) is added there, and a
#     base image with another PHP writes its own next to it.
#
# The setting that points PHP at the cache goes into the layer as well, so an image built
# without it runs as before.
set -e

LAYER="$1"
CACHE=/app/bootstrap/cache/opcache

[ -d "$LAYER/app/bootstrap/cache" ] || { echo "== OPcache not prefilled: no bootstrap/cache"; exit 0; }

# The builder's own /app (FrankenPHP's image ships a demo page there) steps aside meanwhile.
WORK=$(mktemp -d)
if [ -e /app ] && ! mv /app "$WORK/aside"; then echo "== OPcache not prefilled: /app cannot move"; exit 0; fi
if ! mv "$LAYER/app" /app; then
    if [ -e "$WORK/aside" ]; then mv "$WORK/aside" /app; fi
    echo "== OPcache not prefilled: the application cannot move to /app"
    exit 0
fi
SERVER=
restore() {
    if [ -n "$SERVER" ]; then kill "$SERVER" 2>/dev/null || true; fi
    cd /
    if [ ! -e "$LAYER/app" ]; then mv /app "$LAYER/app"; fi
    if [ -e "$WORK/aside" ]; then mv "$WORK/aside" /app; else mkdir -p /app; fi
    rm -rf "$WORK"
}
trap restore EXIT

rm -rf "$CACHE" && mkdir -p "$CACHE" "$WORK/ini" "$WORK/root"
printf '%s\n' 'opcache.enable = 1' 'opcache.enable_cli = 1' "opcache.file_cache = $CACHE" \
    'opcache.file_cache_only = 1' 'opcache.file_update_protection = 0' 'memory_limit = -1' \
    > "$WORK/ini/zzz-prefill.ini"
export PHP_INI_SCAN_DIR=":$WORK/ini"

cd /app
if [ -f artisan ]; then
    php artisan event:cache --no-interaction >/dev/null 2>&1 \
        || echo "== events not cached: the application does not boot without its environment"
    # What `config:cache` loads at the start of a container; the file it writes is the build's
    # environment, so it goes.
    php artisan config:cache --no-interaction >/dev/null 2>&1 || true
    rm -f bootstrap/cache/config.php
fi

cp /usr/local/lib/brewless/opcache-prefill.php "$WORK/root/index.php"
BREWLESS_PREFILL_ROOT=/app BREWLESS_PREFILL_PROGRESS="$WORK/progress" frankenphp php-server --listen 127.0.0.1:2999 --root "$WORK/root" >"$WORK/server.log" 2>&1 &
SERVER=$!
tries=0
until curl -fsS --max-time 600 http://127.0.0.1:2999/ 2>/dev/null | grep -q '^OPcache:'; do
    tries=$((tries + 1))
    if [ "$tries" -gt 200 ]; then echo "== OPcache not prefilled: FrankenPHP did not finish"; rm -rf "$CACHE"; exit 0; fi
    sleep 0.2
done
echo "== OPcache: $(find "$CACHE" -name '*.bin' | wc -l) compiled files"
kill "$SERVER" 2>/dev/null || true
wait "$SERVER" 2>/dev/null || true
SERVER=
cd /

mkdir -p "$LAYER/usr/local/etc/php/conf.d"
# After zz-brewless.ini (the base's, or the application's own docker/php.ini), so it wins.
printf '%s\n' \
    '; Written by the build: OPcache reads the code compiled at build time from here.' \
    "opcache.file_cache = $CACHE" \
    '; The artisan commands a container starts with read it too.' \
    'opcache.enable_cli = 1' \
    > "$LAYER/usr/local/etc/php/conf.d/zz-opcache-file-cache.ini"
