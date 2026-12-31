from fastapi import FastAPI
import os

app = FastAPI(title="Cloud Infrastructure Lab", version="1.0.0")


@app.get("/")
def home():
    return {
        "message": "Advanced Docker Compose Lab",
        "status": "running",
        "environment": os.getenv("APP_ENV", "development"),
    }


@app.get("/health")
def health():
    return {"status": "healthy"}
