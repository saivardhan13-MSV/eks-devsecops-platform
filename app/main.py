"""Minimal service deployed by the platform: a root endpoint, a health check and Prometheus metrics."""

import os

from fastapi import FastAPI, Request, Response
from prometheus_client import CONTENT_TYPE_LATEST, Counter, generate_latest

SERVICE_NAME = "eks-devsecops-platform"

REQUESTS = Counter("http_requests_total", "Total HTTP requests", ["path"])

app = FastAPI(title=SERVICE_NAME)


@app.middleware("http")
async def count_requests(request: Request, call_next):
    response = await call_next(request)
    route = request.scope.get("route")
    REQUESTS.labels(path=route.path if route else "unmatched").inc()
    return response


@app.get("/")
def root() -> dict:
    return {"service": SERVICE_NAME, "version": os.getenv("APP_VERSION", "dev")}


@app.get("/health")
def health() -> dict:
    return {"status": "ok"}


@app.get("/metrics")
def metrics() -> Response:
    return Response(generate_latest(), media_type=CONTENT_TYPE_LATEST)
