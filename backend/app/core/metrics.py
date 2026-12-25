from prometheus_client import (
    CONTENT_TYPE_LATEST,
    CollectorRegistry,
    Counter,
    Histogram,
    generate_latest,
)

METRICS_REGISTRY = CollectorRegistry()

HTTP_REQUESTS_TOTAL = Counter(
    "emberbank_http_requests_total",
    "Total HTTP requests handled by Ember Bank API.",
    labelnames=("method", "path", "status"),
    registry=METRICS_REGISTRY,
)

HTTP_REQUEST_DURATION_SECONDS = Histogram(
    "emberbank_http_request_duration_seconds",
    "HTTP request duration in seconds.",
    labelnames=("method", "path"),
    registry=METRICS_REGISTRY,
)


def render_metrics() -> tuple[bytes, str]:
    return generate_latest(METRICS_REGISTRY), CONTENT_TYPE_LATEST
