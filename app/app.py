import os
import time

from flask import Flask, jsonify, request, Response, render_template
from prometheus_client import Counter, generate_latest, CONTENT_TYPE_LATEST

app = Flask(__name__)

START_TIME = time.time()

APP_VERSION = os.getenv("APP_VERSION", "development")
APP_ENV = os.getenv("APP_ENV", "production")

REQUEST_COUNT = Counter(
    "project_x_http_requests_total",
    "Total HTTP requests",
    ["method", "endpoint"]
)


@app.before_request
def count_requests():
    REQUEST_COUNT.labels(request.method, request.path).inc()


@app.route("/")
def home():
    return render_template("index.html")


@app.route("/api/status")
def api_status():
    return jsonify({
        "project": "Project X",
        "status": "online",
        "version": APP_VERSION,
        "environment": APP_ENV,
        "uptime_seconds": int(time.time() - START_TIME)
    })


@app.route("/health")
def health():
    return jsonify({"status": "healthy"}), 200


@app.route("/metrics")
def metrics():
    return Response(
        generate_latest(),
        mimetype=CONTENT_TYPE_LATEST
    )


if __name__ == "__main__":
    app.run(host="0.0.0.0", port=5000)
