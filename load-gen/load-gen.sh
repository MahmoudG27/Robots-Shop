#!/bin/sh
#
# Run the load-gen image locally with docker.
#   REPO=<registry> TAG=<tag> ./load-gen.sh [-e] [-d] [-n clients] [-t 1h30m] [-h http://host:port]
# REPO/TAG can also come from ../.env if it exists.

NUM_CLIENTS=1      # concurrent simulated users
RUN_TIME=0         # 0 = run forever
HOST="http://localhost:8080"
ERROR=0
DAEMON="-it"
SILENT=0

USAGE="
load-gen.sh

e - error flag (send failing payments too)
d - run in background (implies silent)
n - number of clients
t - time to run, e.g. 30m or 1h30m
h - target host, e.g. http://localhost:8080
"

[ -f ../.env ] && eval "$(grep -E '^[A-Z_]+=' ../.env)"

: "${REPO:?set REPO (e.g. containerregistryrobots.azurecr.io)}"
TAG=${TAG:-latest}

while getopts 'edn:t:h:' OPT
do
    case $OPT in
        e)
            ERROR=1
            ;;
        d)
            DAEMON="-d"
            SILENT=1
            ;;
        n)
            NUM_CLIENTS=$OPTARG
            if ! echo "$NUM_CLIENTS" | grep -Eq '^[0-9]+$'
            then
                echo "$NUM_CLIENTS is not a number, falling back to 1"
                NUM_CLIENTS=1
            fi
            ;;
        t)
            RUN_TIME=$OPTARG
            if ! echo "$RUN_TIME" | grep -Eq '^([0-9]+h)?([0-9]+m)?([0-9]+s)?$'
            then
                echo "Time format 1h30m"
                echo "$USAGE"
                exit 1
            fi
            ;;
        h)
            HOST=$OPTARG
            if ! echo "$HOST" | grep -Eqi '^https?://[a-z0-9]'
            then
                echo "Host must start with http:// or https://"
                echo "$USAGE"
                exit 1
            fi
            ;;
        *)
            echo "$USAGE"
            exit 1
            ;;
    esac
done

echo "Image  ${REPO}/load-gen:${TAG}"
echo "Host   $HOST"
echo "Users  $NUM_CLIENTS"
echo "Time   $RUN_TIME"

docker run \
    $DAEMON \
    --name loadgen \
    --rm \
    -e "HOST=$HOST" \
    -e "NUM_CLIENTS=$NUM_CLIENTS" \
    -e "RUN_TIME=$RUN_TIME" \
    -e "SILENT=$SILENT" \
    -e "ERROR=$ERROR" \
    "${REPO}/load-gen:${TAG}"
