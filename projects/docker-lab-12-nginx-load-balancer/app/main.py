import socket
from fastapi import FastAPI

app = FastAPI()


@app.get("/")
def home():
    return {
        "message": "Docker Load Balancer Lab",
        "worker": socket.gethostname(),
    }


@app.get("/health")
def health():
    return {
        "status": "healthy",
        "worker": socket.gethostname(),
    }
