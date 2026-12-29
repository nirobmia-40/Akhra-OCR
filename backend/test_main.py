import io
from types import SimpleNamespace as NS

import pytest
from fastapi.testclient import TestClient
from google.genai import errors

import main

client = TestClient(main.app)
PNG = b"\x89PNG\r\n\x1a\n" + b"0" * 100


def err(code, msg):
    return errors.APIError(code, {"error": {"message": msg}})


class FakeModels:
    """behaviour: dict model_name -> list of outcomes (text or Exception)."""

    def __init__(self, behaviour, listing=None, list_error=None):
        self.behaviour = {k: list(v) for k, v in behaviour.items()}
        self.listing = listing or []
        self.list_error = list_error
        self.calls = []

    def generate_content(self, model, contents):
        self.calls.append(model)
        outcomes = self.behaviour.get(model)
        if not outcomes:
            raise err(404, f"models/{model} is not found")
        o = outcomes.pop(0) if len(outcomes) > 1 else outcomes[0]
        if isinstance(o, Exception):
            raise o
        return NS(text=o)

    def list(self):
        if self.list_error:
            raise self.list_error
        return self.listing


def use_fake(monkeypatch, behaviour, listing=None, list_error=None):
    fm = FakeModels(behaviour, listing, list_error)
    monkeypatch.setattr(main, "get_client", lambda: NS(models=fm))
    monkeypatch.setattr(main.time, "sleep", lambda s: None)
    monkeypatch.setattr(main, "_working_model", None)
    monkeypatch.delenv("GEMINI_MODEL", raising=False)
    return fm


def post(data=PNG, ctype="image/png"):
    return client.post("/extract", files={"file": ("a.png", io.BytesIO(data), ctype)})


def m(name, actions=("generateContent",)):
    return NS(name=f"models/{name}", supported_actions=list(actions))


def test_health():
    assert client.get("/").json()["status"] == "ok"


def test_success_bengali(monkeypatch):
    use_fake(monkeypatch, {"gemini-flash-latest": ["  আমার সোনার বাংলা\nHello  "]})
    r = post()
    assert r.status_code == 200 and r.json()["text"] == "আমার সোনার বাংলা\nHello"


def test_remembers_working_model(monkeypatch):
    fm = use_fake(monkeypatch, {"gemini-2.5-flash": ["ok"]})
    assert post().status_code == 200          # tries missing ones first, then works
    first_calls = len(fm.calls)
    assert post().status_code == 200          # second time goes straight to it
    assert fm.calls[first_calls] == "gemini-2.5-flash" and len(fm.calls) == first_calls + 1


def test_switches_model_when_first_is_missing(monkeypatch):
    fm = use_fake(monkeypatch, {"gemini-flash-lite-latest": ["from lite"]})
    r = post()
    assert r.status_code == 200 and r.json()["text"] == "from lite"
    assert fm.calls[0] == "gemini-flash-latest"


def test_switches_model_when_quota_hit(monkeypatch):
    use_fake(monkeypatch, {
        "gemini-flash-latest": [err(429, "quota exceeded")],
        "gemini-flash-lite-latest": ["lite works"],
    })
    assert post().json()["text"] == "lite works"


def test_discovers_model_from_google_list(monkeypatch):
    use_fake(
        monkeypatch,
        {"gemini-9-flash": ["found by list"]},
        listing=[m("gemini-9-flash"), m("gemini-9-flash-image"), m("gemma-3"), m("gemini-9-pro")],
    )
    assert post().json()["text"] == "found by list"


def test_env_model_is_tried_first(monkeypatch):
    fm = use_fake(monkeypatch, {"my-model": ["mine"]})
    monkeypatch.setenv("GEMINI_MODEL", "my-model")
    assert post().json()["text"] == "mine" and fm.calls[0] == "my-model"


def test_bad_key_message(monkeypatch):
    use_fake(monkeypatch, {"gemini-flash-latest": [err(400, "API key not valid. Please pass a valid API key.")]})
    r = post()
    assert r.status_code == 500 and "key is not valid" in r.json()["detail"]


def test_location_message(monkeypatch):
    use_fake(monkeypatch, {"gemini-flash-latest": [err(400, "User location is not supported for the API use.")]})
    r = post()
    assert r.status_code == 500 and "location" in r.json()["detail"]


def test_all_quota_gives_429(monkeypatch):
    q = err(429, "quota")
    use_fake(monkeypatch, {n: [q] for n in main.FALLBACK_MODELS})
    assert post().status_code == 429


def test_nothing_works_gives_502_with_hint(monkeypatch):
    use_fake(monkeypatch, {})
    r = post()
    assert r.status_code == 502 and "/check" in r.json()["detail"]


def test_busy_retries_once(monkeypatch):
    fm = use_fake(monkeypatch, {"gemini-flash-latest": [err(503, "overloaded"), "ok"]})
    assert post().status_code == 200 and fm.calls.count("gemini-flash-latest") == 2


def test_empty_ai_answer(monkeypatch):
    use_fake(monkeypatch, {"gemini-flash-latest": [""]})
    assert post().status_code == 422


def test_check_ok(monkeypatch):
    use_fake(monkeypatch, {}, listing=[m("gemini-3-flash"), m("text-embedding-4", ("embedContent",))])
    j = client.get("/check").json()
    assert j["ok"] is True and j["usable_models"] == ["gemini-3-flash"]


def test_check_bad_key(monkeypatch):
    use_fake(monkeypatch, {}, list_error=err(400, "API key not valid"))
    j = client.get("/check").json()
    assert j["ok"] is False and "not valid" in j["problem"]


def test_wrong_type():
    assert post(ctype="application/pdf").status_code == 415


def test_empty_file():
    assert post(data=b"").status_code == 400


def test_too_large():
    assert post(data=b"0" * (main.MAX_IMAGE_MB * 1024 * 1024 + 1)).status_code == 413


def test_no_api_key(monkeypatch):
    monkeypatch.setattr(main, "API_KEY", None)
    r = post()
    assert r.status_code == 500 and "GEMINI_API_KEY" in r.json()["detail"]
