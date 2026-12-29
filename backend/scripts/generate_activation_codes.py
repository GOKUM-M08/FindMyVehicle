"""Admin helper to generate hashed one-time activation codes for GPS trackers.

Usage:
  python scripts/generate_activation_codes.py 860000000000001
  python scripts/generate_activation_codes.py 860000000000001 860000000000002

Print the raw code once for the box sticker / customer handover, and insert
ONLY the SQL row (containing the SHA-256 hash) into Supabase.
"""

from __future__ import annotations

import secrets
import sys
import os

sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
from store import hash_activation_code  # noqa: E402


def main() -> None:
    if len(sys.argv) < 2:
        print("Provide one or more IMEIs as arguments.")
        sys.exit(1)

    for imei in sys.argv[1:]:
        clean_imei = imei.strip()
        raw_code = f"FMV-{secrets.token_hex(2).upper()}-{secrets.token_hex(2).upper()}"
        digest = hash_activation_code(raw_code)
        print(f"-- IMEI: {clean_imei} | Give customer code: {raw_code}")
        print(
            "insert into public.device_activation_codes (imei, code_hash) "
            f"values ('{clean_imei}', '{digest}');\n"
        )


if __name__ == "__main__":
    main()
