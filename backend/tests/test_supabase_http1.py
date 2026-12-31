"""Regression tests ensuring Supabase clients disable HTTP/2 to prevent WinError 10035."""

from __future__ import annotations

import os
import sys
from unittest.mock import MagicMock

import httpx

BACKEND_DIR = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
if BACKEND_DIR not in sys.path:
    sys.path.insert(0, BACKEND_DIR)

import config  # noqa: E402
import database  # noqa: E402


def test_build_supabase_passes_http1_httpx_client(monkeypatch):
    monkeypatch.setattr(config, "SUPABASE_URL", "https://example.supabase.co")
    monkeypatch.setattr(config, "SUPABASE_SERVICE_ROLE_KEY", "test-service-role-key")

    captured: dict = {}
    sentinel_client = MagicMock(name="supabase_client")

    def fake_create_client(url, key, options=None):
        captured["url"] = url
        captured["key"] = key
        captured["options"] = options
        return sentinel_client

    real_httpx_client = httpx.Client
    init_kwargs: list[dict] = []

    def tracking_client(*args, **kwargs):
        init_kwargs.append(kwargs)
        return real_httpx_client(*args, **kwargs)

    monkeypatch.setattr(database, "create_client", fake_create_client)
    monkeypatch.setattr(database.httpx, "Client", tracking_client)

    result = database._build_supabase()
    try:
        assert result is sentinel_client
        assert captured["url"] == "https://example.supabase.co"
        assert captured["key"] == "test-service-role-key"
        options = captured["options"]
        assert options is not None
        assert isinstance(options, database.SyncClientOptions)
        assert isinstance(options.httpx_client, real_httpx_client)
        assert init_kwargs and init_kwargs[0].get("http2") is False
        # Double-check the underlying transport pool really uses HTTP/1.1 only
        assert options.httpx_client._transport._pool._http2 is False
    finally:
        if captured.get("options") and captured["options"].httpx_client:
            captured["options"].httpx_client.close()


def test_build_supabase_returns_none_without_config(monkeypatch):
    monkeypatch.setattr(config, "SUPABASE_URL", "")
    monkeypatch.setattr(config, "SUPABASE_SERVICE_ROLE_KEY", "")
    assert database._build_supabase() is None
