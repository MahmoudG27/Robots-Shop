# ---- build stage: compile wheels (uwsgi needs a C toolchain) ----
FROM python:3.12-slim AS build

RUN apt-get update && apt-get install -y --no-install-recommends \
    build-essential \
    && rm -rf /var/lib/apt/lists/*

COPY requirements.txt .
RUN pip wheel --no-cache-dir --wheel-dir /wheels -r requirements.txt

# ---- runtime stage: no compiler in the final image ----
FROM python:3.12-slim

ENV PYTHONUNBUFFERED=1 \
    PYTHONDONTWRITEBYTECODE=1

WORKDIR /app

COPY --from=build /wheels /wheels
RUN pip install --no-cache-dir /wheels/* && rm -rf /wheels

COPY payment.py rabbitmq.py payment.ini ./

RUN useradd --system --uid 10001 --no-create-home appuser
USER 10001

EXPOSE 8080

CMD ["uwsgi", "--ini", "payment.ini"]
