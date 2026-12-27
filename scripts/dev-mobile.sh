#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
HOST="${WEB_HOST:-127.0.0.1}"
PORT="${WEB_PORT:-8080}"
NGROK_DOMAIN="${NGROK_DOMAIN:-}"
if [[ -z "$NGROK_DOMAIN" ]]; then
  echo "NGROK_DOMAIN is required (e.g. NGROK_DOMAIN=your-domain.ngrok-free.dev ./scripts/dev-mobile.sh)" >&2
  exit 1
fi
NGROK_URL="https://${NGROK_DOMAIN}"
FLUTTER_PID=""
NGROK_PID=""

cleanup() {
  if [[ -n "$FLUTTER_PID" ]] && kill -0 "$FLUTTER_PID" 2>/dev/null; then
    kill "$FLUTTER_PID" 2>/dev/null || true
  fi
  if [[ -n "$NGROK_PID" ]] && kill -0 "$NGROK_PID" 2>/dev/null; then
    kill "$NGROK_PID" 2>/dev/null || true
  fi
  wait 2>/dev/null || true
}
trap cleanup EXIT INT TERM

cd "$ROOT_DIR"

if [[ -z "$(command -v flutter)" ]]; then
  echo "flutter not found in PATH" >&2
  exit 1
fi
if ! command -v ngrok >/dev/null 2>&1; then
  echo "ngrok not found in PATH" >&2
  exit 1
fi

echo "Starting Flutter web server at http://${HOST}:${PORT} ..."
flutter run -d web-server --web-hostname "$HOST" --web-port "$PORT" </dev/null &
FLUTTER_PID=$!

ready=0
for _ in $(seq 1 150); do
  if curl -fsS --max-time 2 "http://${HOST}:${PORT}/" >/dev/null 2>&1; then
    ready=1
    break
  fi
  if ! kill -0 "$FLUTTER_PID" 2>/dev/null; then
    echo "Flutter web server exited before becoming ready" >&2
    exit 1
  fi
  sleep 2
done
if [[ "$ready" -ne 1 ]]; then
  echo "Timed out waiting for Flutter web server" >&2
  exit 1
fi

existing_addr="$(curl -fsS --max-time 2 http://127.0.0.1:4040/api/tunnels 2>/dev/null | python3 - "$NGROK_URL" <<'PY' || true
import json, sys
url = sys.argv[1]
try:
    data = json.load(sys.stdin)
except Exception:
    sys.exit(0)
for tunnel in data.get("tunnels", []):
    if tunnel.get("public_url") == url:
        print(tunnel.get("config", {}).get("addr", ""))
        break
PY
)"

if [[ "$existing_addr" == "http://localhost:${PORT}" || "$existing_addr" == "http://127.0.0.1:${PORT}" || "$existing_addr" == "https://localhost:${PORT}" || "$existing_addr" == "https://127.0.0.1:${PORT}" ]]; then
  echo "Reusing running ngrok tunnel for ${NGROK_URL}"
elif [[ -n "$existing_addr" ]]; then
  echo "ngrok URL ${NGROK_URL} is already serving ${existing_addr}; stop that tunnel or set NGROK_DOMAIN to a different domain." >&2
  exit 1
else
  echo "Starting ngrok tunnel for ${NGROK_URL} ..."
  ngrok http "$PORT" --url "$NGROK_URL" --log stdout &
  NGROK_PID=$!
fi

echo
echo "Mobile preview URL: ${NGROK_URL}"
echo "Press Ctrl+C to stop."
wait "$FLUTTER_PID"
