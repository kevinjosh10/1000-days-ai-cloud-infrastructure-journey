const http = require("http");

const server = http.createServer((req, res) => {
    res.writeHead(200, { "Content-Type": "application/json" });
    res.end(
        JSON.stringify({
            service: "node-api",
            status: "healthy",
            day: 300,
        })
    );
});

server.listen(3000, "0.0.0.0");
