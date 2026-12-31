#!/usr/bin/env python3
"""Reject Supabase status output unless required service URLs match local ports."""

import json
import sys
from urllib.parse import urlsplit


def main() -> int:
    try:
        status = json.load(sys.stdin)
        expected = {
            "API_URL": ({"http"}, 54321, {"", "/"}),
            "DB_URL": ({"postgres", "postgresql"}, 54322, {"", "/postgres"}),
            "MAILPIT_URL": ({"http"}, 54324, {"", "/"}),
        }
        for key, (schemes, port, paths) in expected.items():
            value = status[key]
            if not isinstance(value, str):
                raise ValueError
            endpoint = urlsplit(value)
            if (
                endpoint.scheme not in schemes
                or endpoint.hostname not in {"127.0.0.1", "localhost", "::1"}
                or endpoint.port != port
                or endpoint.path not in paths
                or endpoint.query
                or endpoint.fragment
                or (key != "DB_URL" and "@" in endpoint.netloc)
                or (key == "DB_URL" and endpoint.username != "postgres")
            ):
                raise ValueError
    except (KeyError, TypeError, ValueError, json.JSONDecodeError):
        print("Supabase reported a non-local or unexpected endpoint.", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
