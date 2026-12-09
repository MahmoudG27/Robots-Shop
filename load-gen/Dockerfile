FROM python:3.12-slim

ENV PYTHONUNBUFFERED=1 \
    PYTHONDONTWRITEBYTECODE=1

WORKDIR /load

# locust ships wheels for all its deps; no compiler needed
COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt

COPY entrypoint.sh robot-shop.py ./
RUN chmod +x entrypoint.sh

RUN useradd --system --uid 10001 --no-create-home loadgen
USER 10001

ENTRYPOINT ["./entrypoint.sh"]
