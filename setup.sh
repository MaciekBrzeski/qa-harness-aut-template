#!/usr/bin/env bash
# Generic AUT fixture bootstrap for qa-harness-template consumers.
#
# Contract:
#   - `./setup.sh`            boots `docker compose up -d`, waits for
#                             $HEALTH_URL to return 2xx, optionally runs
#                             $SEED_CMD, and returns 0 when ready.
#   - `./setup.sh down`       stops + removes containers (keeps volumes).
#   - `./setup.sh wipe`       stops + removes containers AND volumes.
#   - `./setup.sh logs`       tails the current stack's logs.
#   - `./setup.sh status`     reports container state + health endpoint.
#
# Reads .env (copy from .env.example) for:
#   HEALTH_URL, HEALTH_TIMEOUT, READY_PATTERN, SEED_CMD
#
# Auto-detects whether sudo is needed for Docker. Will not re-seed if the
# stack is already healthy from a previous run.

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$SCRIPT_DIR"

if [[ -f .env ]]; then
  # shellcheck disable=SC1091
  set -a; source .env; set +a
elif [[ -f .env.example ]]; then
  echo "[setup] no .env — copying .env.example (edit if your AUT needs customisation)"
  cp .env.example .env
  set -a; source .env; set +a
fi

HEALTH_URL="${HEALTH_URL:-http://localhost:8080/}"
HEALTH_TIMEOUT="${HEALTH_TIMEOUT:-180}"
READY_PATTERN="${READY_PATTERN:-}"
SEED_CMD="${SEED_CMD:-}"

DC="docker compose"
if ! docker compose version >/dev/null 2>&1; then
  DC="docker-compose"
fi

SUDO=""
if ! docker ps >/dev/null 2>&1; then
  SUDO="sudo"
fi

dc() { $SUDO $DC "$@"; }

wait_for_health() {
  local deadline=$(( $(date +%s) + HEALTH_TIMEOUT ))
  local attempt=0
  while (( $(date +%s) < deadline )); do
    attempt=$(( attempt + 1 ))
    local code body
    body=$(curl -fsSL --max-time 5 "$HEALTH_URL" 2>/dev/null || true)
    if [[ -n "$body" ]]; then
      if [[ -z "$READY_PATTERN" ]] || echo "$body" | grep -qE "$READY_PATTERN"; then
        echo "[setup] AUT healthy after ${attempt} probes"
        return 0
      fi
    fi
    sleep 2
  done
  echo "[setup] !!! AUT not healthy after ${HEALTH_TIMEOUT}s — dumping logs:" >&2
  dc logs --tail=100 || true
  return 1
}

run_seed() {
  if [[ -z "$SEED_CMD" ]]; then
    return 0
  fi
  if [[ -f seed/.restored ]]; then
    echo "[setup] seed already restored (seed/.restored exists)"
    return 0
  fi
  echo "[setup] running SEED_CMD: $SEED_CMD"
  if eval "$SEED_CMD"; then
    touch seed/.restored
    echo "[setup] seed restored — marker at seed/.restored"
  else
    echo "[setup] !!! seed command failed" >&2
    return 1
  fi
}

case "${1:-up}" in
  up|"")
    echo "[setup] starting stack via $DC"
    dc up -d
    echo "[setup] waiting for $HEALTH_URL (timeout ${HEALTH_TIMEOUT}s)"
    wait_for_health
    run_seed
    echo ""
    echo "[setup] AUT is ready at $HEALTH_URL"
    ;;
  down)
    echo "[setup] stopping containers (keeping volumes)"
    dc down
    ;;
  wipe)
    echo "[setup] stopping + removing volumes"
    dc down -v
    rm -f seed/.restored
    ;;
  logs)
    dc logs -f --tail=200
    ;;
  status)
    dc ps
    echo ""
    echo "[setup] probing $HEALTH_URL"
    curl -sI "$HEALTH_URL" | head -5 || echo "unreachable"
    ;;
  *)
    echo "usage: $0 [up|down|wipe|logs|status]" >&2
    exit 2
    ;;
esac
