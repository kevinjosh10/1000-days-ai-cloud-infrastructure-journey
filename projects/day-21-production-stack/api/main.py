import json
import uuid

import psycopg
import redis
from fastapi import FastAPI

app = FastAPI()

r = redis.Redis(host="redis", port=6379, decode_responses=True)


def get_db():
    with open("/run/secrets/db_password") as f:
        password = f.read().strip()

    return psycopg.connect(
        host="postgres",
        dbname="appdb",
        user="appuser",
        password=password,
    )


@app.get("/")
def root():
    return {"message": "Production API running"}


@app.get("/health")
def health():
    return {"status": "healthy"}


@app.get("/db-check")
def db_check():
    with get_db() as conn:
        result = conn.execute("SELECT 1").fetchone()
    return {"database": result[0]}


@app.post("/jobs")
def create_job():
    job_id = str(uuid.uuid4())
    r.lpush("jobs", json.dumps({"job_id": job_id}))
    return {"job_id": job_id, "status": "queued"}
