"""INF 345 Week 12 - Prometheus metrics and JSON logs for a Flask app.

1. pip install prometheus-client==0.26.0      (and add that line to requirements.txt)
2. Copy this file next to your app and register the request instrumentation.
3. In your app, right after app = Flask(__name__):

       from app.metrics import add_metrics
       add_metrics(app)

Then GET /metrics answers in the Prometheus text format.
"""
import json
import sys
import threading
import time

from flask import Response, g, request
from prometheus_client import CONTENT_TYPE_LATEST, Counter, Histogram, generate_latest

# BLANK 1 - which metric type only ever goes up? (how many requests were served)
REQUESTS = Counter("http_requests_total", "Requests served, by method, route and status code.",
                ["method", "route", "code"])

# BLANK 2 - which metric type sorts each duration into buckets, so that a percentile can be
# computed later - even across many Pods? (an average cannot be; a summary cannot be added up)
DURATION = Histogram("http_request_duration_seconds", "Time to answer a request, in seconds.",
                ["method", "route"])

# Flask answers several requests at once (threads). print() writes the text and the newline
# separately, so two threads can mix their lines. One write per line, one thread at a time.
_LOG_LOCK = threading.Lock()


def add_metrics(app):
    @app.before_request
    def _start():
        g.m6_start = time.perf_counter()

    @app.after_request
    def _record(response):
        seconds = time.perf_counter() - g.get("m6_start", time.perf_counter())
        # BLANK 3 - the route TEMPLATE Flask matched ("/notes/<id>"), never request.path
        # ("/notes/42"): one label value per URL would make one time series per URL.
        route = request.url_rule.rule if request.url_rule else "unmatched"
        REQUESTS.labels(request.method, route, str(response.status_code)).inc()
        DURATION.labels(request.method, route).observe(seconds)
        # One JSON object per line, on stdout: `kubectl logs ... | jq` and Loki can read it.
        line = json.dumps({"level": "info", "msg": "request", "method": request.method,
                           "route": route, "status": response.status_code,
                           "duration_s": round(seconds, 4)})
        with _LOG_LOCK:
            sys.stdout.write(line + "\n")
            sys.stdout.flush()
        return response

    @app.get("/metrics")
    def metrics():
        return Response(generate_latest(), headers={"Content-Type": CONTENT_TYPE_LATEST})
