from fastapi import FastAPI
import numpy as np
from sklearn.linear_model import LinearRegression

app = FastAPI(title="Production ML Service")

# Simple ML training example
X = np.array([[1], [2], [3], [4], [5]])
y = np.array([2, 4, 6, 8, 10])

model = LinearRegression()
model.fit(X, y)


@app.get("/")
def home():
    return {
        "service": "Python ML API",
        "status": "running",
    }


@app.get("/predict/{value}")
def predict(value: float):
    prediction = model.predict(np.array([[value]]))
    return {
        "input": value,
        "prediction": float(prediction[0]),
    }


@app.get("/health")
def health():
    return {"status": "healthy"}
