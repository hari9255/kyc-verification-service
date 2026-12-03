"""KYC Verification Assistant - FastAPI service (synthetic data only).

POST /verify  reads a KYC document (text), extracts fields, checks them and
              returns a verification summary with a confidence score.
GET  /health  liveness and readiness probe for Kubernetes.

All configuration comes from environment variables (ConfigMap / Secret).
Logs are one JSON line per event, with a correlation ID per request.
"""
import json
import logging
import os
import re
import sys
import time
import uuid
from datetime import date, datetime, timezone

from fastapi import FastAPI, Header, HTTPException, Request
from fastapi.responses import JSONResponse
from pydantic import BaseModel, Field

from app.screening import screen_watchlist

APP_VERSION = os.getenv("APP_VERSION", "dev")
APP_ENV = os.getenv("APP_ENV", "local")
CONFIDENCE_THRESHOLD = float(os.getenv("CONFIDENCE_THRESHOLD", "0.85"))
API_KEY = os.getenv("API_KEY", "")  # injected from a Kubernetes Secret, never baked in
POD = os.getenv("HOSTNAME", "local")


class JsonFormatter(logging.Formatter):
    def format(self, record: logging.LogRecord) -> str:
        entry = {
            "timestamp": datetime.now(timezone.utc).isoformat(timespec="milliseconds"),
            "level": record.levelname,
            "service": "kyc-verification",
            "version": APP_VERSION,
            "env": APP_ENV,
            "pod": POD,
            "message": record.getMessage(),
        }
        entry.update(getattr(record, "fields", {}))
        return json.dumps(entry)


handler = logging.StreamHandler(sys.stdout)
handler.setFormatter(JsonFormatter())
log = logging.getLogger("kyc")
log.handlers = [handler]
log.setLevel(os.getenv("LOG_LEVEL", "INFO"))
log.propagate = False

app = FastAPI(title="KYC Verification Assistant", version=APP_VERSION)


class VerifyRequest(BaseModel):
    document_type: str = Field(pattern="^(passport|national_id|driving_licence)$")
    document_text: str = Field(min_length=10, max_length=5000)


ID_PATTERNS = {
    "passport": r"\b[A-Z][0-9]{7}\b",
    "national_id": r"\b[0-9]{4}-[0-9]{4}-[0-9]{4}\b",
    "driving_licence": r"\b[A-Z]{2}[0-9]{6}\b",
}


def extract_fields(doc_type: str, text: str) -> dict:
    def find(pattern):
        m = re.search(pattern, text, re.IGNORECASE)
        return m.group(1).strip() if m else None

    id_match = re.search(ID_PATTERNS[doc_type], text)
    return {
        "name": find(r"name\s*[:=]\s*([A-Za-z .'-]{2,60})"),
        "date_of_birth": find(r"(?:dob|date of birth)\s*[:=]\s*(\d{4}-\d{2}-\d{2})"),
        "expiry_date": find(r"(?:expiry|expires)\s*[:=]\s*(\d{4}-\d{2}-\d{2})"),
        "document_number": id_match.group(0) if id_match else None,
    }


def score(fields: dict, watchlist_hit: bool = False) -> tuple[float, list[str]]:
    """Weighted checks. Returns confidence (0-1) and the list of failed checks."""
    checks, failed, today = [], [], date.today()

    def check(name, weight, ok):
        checks.append(weight if ok else 0)
        if not ok:
            failed.append(name)

    dob = _parse(fields["date_of_birth"])
    expiry = _parse(fields["expiry_date"])
    check("name_present", 0.2, bool(fields["name"]))
    check("document_number_valid", 0.3, bool(fields["document_number"]))
    check("adult", 0.2, bool(dob) and (today - dob).days >= 18 * 365)
    check("not_expired", 0.3, bool(expiry) and expiry > today)
    if watchlist_hit:
        failed.append("watchlist_hit")
        return 0.0, failed
    return round(sum(checks), 2), failed


def _parse(value):
    try:
        return datetime.strptime(value, "%Y-%m-%d").date() if value else None
    except ValueError:
        return None


@app.middleware("http")
async def correlation_and_access_log(request: Request, call_next):
    cid = request.headers.get("x-correlation-id") or str(uuid.uuid4())
    request.state.correlation_id = cid
    start = time.perf_counter()
    status = 500
    try:
        response = await call_next(request)
        status = response.status_code
    except Exception as exc:  # unhandled error: log it with the correlation ID
        log.error("unhandled_error", extra={"fields": {
            "correlation_id": cid, "path": request.url.path, "error": type(exc).__name__}})
        response = JSONResponse(status_code=500, content={"error": "internal_error", "correlation_id": cid})
    response.headers["x-correlation-id"] = cid
    if request.url.path != "/health":  # keep probe noise out of the logs
        log.log(logging.ERROR if status >= 500 else logging.INFO, "request", extra={"fields": {
            "event": "request", "correlation_id": cid, "method": request.method,
            "path": request.url.path, "status": status,
            "latency_ms": round((time.perf_counter() - start) * 1000, 1)}})
    return response


@app.get("/health")
def health():
    return {"status": "ok", "version": APP_VERSION, "env": APP_ENV}


@app.post("/verify")
def verify(body: VerifyRequest, request: Request, x_api_key: str = Header(default="")):
    if API_KEY and x_api_key != API_KEY:
        raise HTTPException(status_code=401, detail="invalid api key")
    cid = request.state.correlation_id
    fields = extract_fields(body.document_type, body.document_text)
    screening = screen_watchlist(fields["name"])
    confidence, failed = score(fields, screening["hit"])
    # The service never rejects a customer: low confidence goes to a human reviewer.
    decision = "verified" if confidence >= CONFIDENCE_THRESHOLD else "needs_human_review"
    log.info("verification", extra={"fields": {
        "event": "verification", "correlation_id": cid, "document_type": body.document_type,
        "confidence": confidence, "decision": decision, "failed_checks": failed}})
    return {
        "correlation_id": cid,
        "document_type": body.document_type,
        "fields_found": {k: v is not None for k, v in fields.items()},
        "confidence": confidence,
        "decision": decision,
        "failed_checks": failed,
        "screening_source": screening["source"],
        "summary": f"{len(failed)} check(s) failed; decision: {decision}",
        "version": APP_VERSION,
    }
