import os

from fastapi import FastAPI

app = FastAPI(
    title="Production FastAPI Service",
    version="1.0.0",
)

APP_ENV = os.getenv("APP_ENV", "production")


@app.get("/")
def home():
    return {
        "message": "FastAPI container is running",
        "environment": APP_ENV,
    }


@app.get("/health")
def health():
    return {"status": "healthy"}


@app.get("/info")
def info():
    return {
        "service": "fastapi-microservice",
        "environment": APP_ENV,
        "port": 8080,
    }
