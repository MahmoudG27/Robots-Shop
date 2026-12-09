# Load Generation

A [Locust](https://locust.io) script ([robot-shop.py](robot-shop.py)) that simulates shoppers: browse the catalogue, rate products, add to cart, change quantities, pick shipping and pay. It also logs in as the seeded `user` / `password` account.

It is deliberately separate from the main docker-compose file, so the shop can run without load.

## Configuration

All settings are environment variables read by [entrypoint.sh](entrypoint.sh):

| Variable      | Default  | Meaning |
|---------------|----------|---------|
| `HOST`        | required | Target, e.g. `http://web:8080` |
| `NUM_CLIENTS` | `1`      | Concurrent simulated users |
| `RAMP_RATE`   | `1`      | Users started per second |
| `RUN_TIME`    | `0`      | How long to run (`30m`, `1h30m`, `90s`). `0` = forever |
| `ERROR`       | `0`      | `1` = also send payments for a non-existent cart (error traffic) |
| `SILENT`      | `0`      | `1` = print only the final summary |

> **Payment gateway:** every checkout makes the payment service call `PAYMENT_GATEWAY` (default `https://paypal.com/`). For load tests, set `PAYMENT_GATEWAY=none` on the **payment** service so you don't send traffic to a real third-party site.

> **Rate limiting:** cart allows `RATE_LIMIT_MAX` requests/minute per client IP (default 100). The script spreads users across 7 fake IPs via `X-Forwarded-For`; for heavy runs raise `RATE_LIMIT_MAX` on cart, or set it to `0` to disable.

## Docker Compose

```shell
docker compose -f infra/docker-compose/docker-compose-loadgen.yaml --profile testing up --build
```

## Build / run the image yourself

```shell
REPO=<registry> TAG=<tag> ./build.sh          # build
REPO=<registry> TAG=<tag> ./build.sh push     # build and push

REPO=<registry> TAG=<tag> ./load-gen.sh -h http://localhost:8080 -n 10 -t 30m
```

`load-gen.sh` options: `-h` host, `-n` clients, `-t` run time, `-e` error traffic, `-d` run detached (silent). `REPO`/`TAG` may also be set in `../.env`.

Or directly:

```shell
docker run --rm \
  -e "HOST=http://host:8080" \
  -e "NUM_CLIENTS=5" \
  -e "RUN_TIME=1h30m" \
  -e "SILENT=1" \
  <registry>/load-gen:<tag>
```

## Kubernetes

Manifests are in [infra/k8s/load-gen](../infra/k8s/load-gen):

```shell
# one-off run (50 users for 30 minutes)
kubectl apply -f infra/k8s/load-gen/run-as-a-job.yml

# every hour, 5 users for 10 minutes
kubectl apply -f infra/k8s/load-gen/cronJob.yml
```

Check the settings in each file first.
