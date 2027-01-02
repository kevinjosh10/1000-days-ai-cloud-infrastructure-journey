FROM python:3.12-slim

WORKDIR /app

RUN groupadd --system app && \
    useradd --system --gid app app

RUN pip install --no-cache-dir redis psycopg[binary]

COPY --chown=app:app worker.py .

USER app

CMD ["python", "worker.py"]
