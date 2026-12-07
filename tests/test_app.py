from app.app import app


def test_home():
    response = app.test_client().get("/")
    assert response.status_code == 200
    assert b"Project X" in response.data


def test_api_status():
    response = app.test_client().get("/api/status")
    assert response.status_code == 200
    assert response.json["project"] == "Project X"
    assert response.json["status"] == "online"


def test_health():
    response = app.test_client().get("/health")
    assert response.status_code == 200
    assert response.json["status"] == "healthy"


def test_metrics():
    response = app.test_client().get("/metrics")
    assert response.status_code == 200
    assert "project_x_http_requests_total" in response.text
