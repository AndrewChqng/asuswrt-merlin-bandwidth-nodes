#!/bin/sh
HG_DIR="/tmp/mnt/<USB_LABEL>/honeygain"
CONF="$HG_DIR/honeygain.conf"
PIDFILE="/var/run/honeygain-supervisor.pid"

if [ -f "$PIDFILE" ] && kill -0 "$(cat "$PIDFILE")" 2>/dev/null; then
    logger -t "honeygain" "Already running (supervisor PID $(cat "$PIDFILE"))."
    exit 0
fi
echo $$ > "$PIDFILE"
trap "rm -f $PIDFILE; exit 0" INT TERM EXIT

if [ ! -f "$CONF" ]; then
    logger -t "honeygain" "Missing config: $CONF"
    exit 1
fi

. "$CONF"

if [ -z "$HG_EMAIL" ] || [ -z "$HG_PASS" ] || [ "$HG_TOU_ACCEPT" != "1" ]; then
    logger -t "honeygain" "Not started: set HG_EMAIL, HG_PASS, and HG_TOU_ACCEPT=1 in $CONF"
    exit 0
fi

while true; do
    logger -t "honeygain" "Starting honeygain (device=$HG_DEVICE)..."
    "$HG_DIR/run.sh" -tou-accept -email "$HG_EMAIL" -pass "$HG_PASS" -device "$HG_DEVICE" 2>&1 | logger -t "honeygain"
    logger -t "honeygain" "honeygain exited; restarting in 15s..."
    sleep 15
done
