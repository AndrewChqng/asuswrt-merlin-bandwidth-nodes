#!/bin/sh
# Reference only: EarnApp was tested and later removed from the router.
EA_DIR="/tmp/mnt/<USB_LABEL>/earnapp"
PIDFILE="/var/run/earnapp-supervisor.pid"

if [ -f "$PIDFILE" ] && kill -0 "$(cat "$PIDFILE")" 2>/dev/null; then
    logger -t "earnapp" "Already running (supervisor PID $(cat "$PIDFILE"))."
    exit 0
fi
echo $$ > "$PIDFILE"
trap "rm -f $PIDFILE; exit 0" INT TERM EXIT

mkdir -p "$EA_DIR/etc"
ln -sfn "$EA_DIR/etc" /etc/earnapp

# Ensure EarnApp does not exit immediately on first run
[ -f "$EA_DIR/etc/status" ] || echo -n enabled > "$EA_DIR/etc/status"

while true; do
    logger -t "earnapp" "Starting earnapp..."
    "$EA_DIR/earnapp" run 2>&1 | logger -t "earnapp"
    logger -t "earnapp" "earnapp exited; restarting in 15s..."
    sleep 15
done
