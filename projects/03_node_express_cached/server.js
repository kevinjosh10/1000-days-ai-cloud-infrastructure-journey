const express = require("express");

const app = express();
const PORT = process.env.PORT || 3000;

app.use(express.json());

app.get("/", (req, res) => {
    res.json({
        message: "Docker Cached Express API",
        status: "running",
        version: "1.0.0",
    });
});

app.get("/health", (req, res) => {
    res.status(200).json({
        status: "healthy",
        uptime: process.uptime(),
    });
});

app.get("/api/info", (req, res) => {
    res.json({
        application: "Node Express API",
        environment: process.env.NODE_ENV || "production",
        platform: process.platform,
    });
});

app.listen(PORT, "0.0.0.0", () => {
    console.log(`Server running on port ${PORT}`);
});
