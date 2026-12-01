#!/bin/sh
set -e

# One image, one binary. The first argument says what it does:
#   web            serve HTTP (default)
#   anything else  is passed to the application's own console, such as `migrate --force`
#
# The build puts the application's binary at /app/.brewless/app. The server
# listens where serverless containers send traffic: every interface, on $PORT.

cd /app

export SERVER_HOST="${SERVER_HOST:-0.0.0.0}"
export SERVER_PORT="${PORT:-8080}"

if [ "${1:-web}" = web ]; then
    exec /app/.brewless/app
fi

exec /app/.brewless/app "$@"
