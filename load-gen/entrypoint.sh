#!/bin/sh
#
# Env:
#   HOST         target, e.g. http://web:8080            (required)
#   NUM_CLIENTS  concurrent simulated users               (default 1)
#   RAMP_RATE    users started per second                (default 1)
#   RUN_TIME     how long to run, e.g. 30m, 1h30m; 0/unset = forever
#   ERROR        1 = also send deliberately failing payments
#   SILENT       1 = only print the final summary

if [ -z "$HOST" ]; then
    echo "HOST env not set"
    exit 1
fi

NUM_CLIENTS=${NUM_CLIENTS:-1}
RAMP_RATE=${RAMP_RATE:-1}
RUN_TIME=${RUN_TIME:-0}
SILENT=${SILENT:-0}

if ! echo "$NUM_CLIENTS" | grep -Eq '^[0-9]+$'; then
    echo "NUM_CLIENTS must be a number"
    exit 1
fi

if [ "$NUM_CLIENTS" -eq 0 ]; then
    NUM_CLIENTS=1
fi

set -- -f robot-shop.py --host "$HOST" --headless -u "$NUM_CLIENTS" -r "$RAMP_RATE"

if [ "$RUN_TIME" != "0" ]; then
    if echo "$RUN_TIME" | grep -Eq '^([0-9]+h)?([0-9]+m)?([0-9]+s)?$'; then
        set -- "$@" -t "$RUN_TIME"
    else
        echo "RUN_TIME must look like 1h30m, 30m or 90s"
        exit 1
    fi
fi

if [ "$SILENT" = "1" ]; then
    # keep the final stats, drop the periodic tables and per-request logging
    set -- "$@" --only-summary --loglevel WARNING
fi

if [ "$RUN_TIME" = "0" ]; then DURATION="forever"; else DURATION="$RUN_TIME"; fi
echo "Starting $NUM_CLIENTS clients against $HOST for $DURATION"

# exec: locust becomes PID 1 and receives SIGTERM (prints summary, exits cleanly)
exec locust "$@"
