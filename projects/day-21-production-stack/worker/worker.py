import json
import time

import psycopg
import redis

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


print("Worker started...")

while True:
    job = r.brpop("jobs", timeout=5)
    if job:
        _, payload = job
        job_id = json.loads(payload)["job_id"]
        print(f"Processing job: {job_id}")
        with get_db() as conn:
            conn.execute(
                """
                INSERT INTO jobs (job_id, status)
                VALUES (%s, %s)
                ON CONFLICT (job_id)
                DO UPDATE SET status = EXCLUDED.status
                """,
                (job_id, "completed"),
            )
        print(f"Completed job: {job_id}")
    else:
        time.sleep(1)
