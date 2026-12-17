from fastapi.testclient import TestClient

from main import app

client = TestClient(app)


def test_root_returns_service_and_version(monkeypatch):
    monkeypatch.setenv("APP_VERSION", "abc123")
    response = client.get("/")
    assert response.status_code == 200
    assert response.json() == {"service": "eks-devsecops-platform", "version": "abc123"}


def test_root_defaults_version_to_dev(monkeypatch):
    monkeypatch.delenv("APP_VERSION", raising=False)
    assert client.get("/").json()["version"] == "dev"


def test_health_ok():
    response = client.get("/health")
    assert response.status_code == 200
    assert response.json() == {"status": "ok"}


def test_metrics_exposes_request_counter():
    client.get("/")
    response = client.get("/metrics")
    assert response.status_code == 200
    assert "http_requests_total" in response.text
    assert 'path="/"' in response.text
