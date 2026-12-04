from flask import Flask, jsonify, request, Response
from prometheus_client import Counter, generate_latest, CONTENT_TYPE_LATEST

app = Flask(__name__)

REQUEST_COUNT = Counter(
    "project_x_http_requests_total",
    "Total HTTP requests",
    ["method", "endpoint"]
)


@app.before_request
def count_requests():
    REQUEST_COUNT.labels(
        request.method,
        request.path
    ).inc()


@app.route("/")
def home():
    return jsonify({
        "project": "Project X",
        "message": "Welcome to Project X!",
        "status": "running"
    })


@app.route("/health")
def health():
    return jsonify({
        "status": "healthy"
    }), 200


@app.route("/metrics")
def metrics():
    return Response(
        generate_latest(),
        mimetype=CONTENT_TYPE_LATEST
    )


if __name__ == "__main__":
    app.run(host="0.0.0.0", port=5000)
