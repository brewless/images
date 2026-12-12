#!/bin/sh
set -e

# One image, several roles. The role is the first argument:
#   web        serve HTTP (default)
#   worker     process the queue
#   scheduler  run the scheduler once, for a cron trigger
#   anything else is passed to the application's console

cd /app

# One line per step on stderr, so the logs show where a cold start goes: the
# uptime of the (micro)VM tells how long the container ran before this script.
started=$(date +%s%3N)
mark() {
    echo "brewless: startup ${1} +$(( $(date +%s%3N) - started ))ms uptime=$(cut -d' ' -f1 /proc/uptime)s role=${role}" >&2
}
role=${1:-web}
mark entrypoint

if [ -f artisan ]; then
    # Configuration comes from the environment of this container, so it can
    # only be cached here, not at build time.
    php artisan config:cache --no-interaction >/dev/null
    mark config:cache
    php artisan route:cache --no-interaction >/dev/null
    mark route:cache
    php artisan view:cache --no-interaction >/dev/null
    mark view:cache
fi

case "${1:-web}" in
    web)
        exec frankenphp run --config /etc/frankenphp/Caddyfile
        ;;
    worker)
        shift
        exec php artisan queue:work --no-interaction --tries=3 --max-time=3300 "$@"
        ;;
    scheduler)
        exec php artisan schedule:run --no-interaction
        ;;
    *)
        exec php artisan "$@"
        ;;
esac
