import pytest
from fastapi.testclient import TestClient

import app.main as main

client = TestClient(main.app)

GOOD_DOC = ("Name: Asha Rao\nDate of birth: 1990-04-12\n"
            "Passport number: K1234567\nExpiry: 2031-08-30")


@pytest.fixture(autouse=True)
def offline_screening(monkeypatch):
    """Unit tests stay fast and offline: the watchlist screening call is replaced by a stub."""
    monkeypatch.setattr(main, "screen_watchlist",
                        lambda name: {"hit": name == "Blocked Person", "source": "stub"})


def test_health():
    r = client.get("/health")
    assert r.status_code == 200
    assert r.json()["status"] == "ok"


def test_verify_good_document_is_verified():
    r = client.post("/verify", json={"document_type": "passport", "document_text": GOOD_DOC})
    assert r.status_code == 200
    body = r.json()
    assert body["decision"] == "verified"
    assert body["confidence"] == 1.0
    assert r.headers["x-correlation-id"] == body["correlation_id"]


def test_expired_document_goes_to_human_review():
    doc = GOOD_DOC.replace("2031-08-30", "2020-01-01")
    r = client.post("/verify", json={"document_type": "passport", "document_text": doc})
    assert r.json()["decision"] == "needs_human_review"
    assert "not_expired" in r.json()["failed_checks"]


def test_correlation_id_is_propagated():
    r = client.post("/verify", headers={"x-correlation-id": "test-123"},
                    json={"document_type": "passport", "document_text": GOOD_DOC})
    assert r.headers["x-correlation-id"] == "test-123"


def test_bad_input_is_rejected():
    r = client.post("/verify", json={"document_type": "selfie", "document_text": "x"})
    assert r.status_code == 422


def test_watchlist_hit_goes_to_human_review():
    doc = GOOD_DOC.replace("Asha Rao", "Blocked Person")
    r = client.post("/verify", json={"document_type": "passport", "document_text": doc})
    assert r.json()["confidence"] == 0.0
    assert "watchlist_hit" in r.json()["failed_checks"]
