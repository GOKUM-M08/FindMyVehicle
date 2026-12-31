"""Supabase and Redis clients (reused pattern from reference backend)."""

from typing import Optional
import httpx
from redis import Redis
from supabase import Client, create_client
from supabase.lib.client_options import SyncClientOptions
import config


class DummyRedis:
    """In-memory Redis fallback for local development and tests."""

    def __init__(self) -> None:
        self._kv: dict[str, str] = {}
        self._hash: dict[str, dict[str, str]] = {}

    def get(self, name: str) -> Optional[str]:
        return self._kv.get(name)

    def set(self, name: str, value: object, ex: Optional[int] = None) -> bool:
        self._kv[name] = str(value)
        return True

    def delete(self, *names: str) -> int:
        count = 0
        for name in names:
            if name in self._kv:
                del self._kv[name]
                count += 1
            if name in self._hash:
                del self._hash[name]
                count += 1
        return count

    def hgetall(self, name: str) -> dict[str, str]:
        return dict(self._hash.get(name, {}))

    def hset(
        self,
        name: str,
        key: Optional[str] = None,
        value: object = None,
        mapping: Optional[dict] = None,
    ) -> bool:
        self._hash.setdefault(name, {})
        if mapping:
            for k, v in mapping.items():
                self._hash[name][str(k)] = "" if v is None else str(v)
        if key is not None:
            self._hash[name][str(key)] = "" if value is None else str(value)
        return True

    def expire(self, name: str, time: int) -> bool:
        return True


def _build_supabase() -> Optional[Client]:
    if not config.SUPABASE_URL or not config.SUPABASE_SERVICE_ROLE_KEY:
        return None
    http_client = httpx.Client(http2=False, timeout=30.0)
    options = SyncClientOptions(httpx_client=http_client)
    return create_client(
        config.SUPABASE_URL,
        config.SUPABASE_SERVICE_ROLE_KEY,
        options=options,
    )


def _build_redis():
    if config.UPSTASH_REDIS_HOST:
        return Redis(
            host=config.UPSTASH_REDIS_HOST,
            port=config.UPSTASH_REDIS_PORT,
            password=config.UPSTASH_REDIS_TOKEN,
            ssl=True,
            decode_responses=True,
        )
    return DummyRedis()


supabase: Optional[Client] = _build_supabase()
redis_client = _build_redis()
