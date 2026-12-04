from app.app import app


def test_home():
    client = app.test_client()
    response = client.get("/")

    assert response.status_code == 200
    assert response.json["project"] == "Project X"


def test_health():
    client = app.test_client()
    response = client.get("/health")

    assert response.status_code == 200
    assert response.json["status"] == "healthy"


def test_metrics():
    client = app.test_client()
    response = client.get("/metrics")

    assert response.status_code == 200
    assert "project_x_http_requests_total" in response.text
