#!/usr/bin/env bash
# deploy.sh — pull files from GitHub via curl, sync to Hermes data dir, restart container
# Run this on the Synology NAS as your own user (sudo access required for chown + docker).
# No git required — uses curl to fetch files directly from GitHub.
set -euo pipefail

REPO_RAW="https://raw.githubusercontent.com/ameshach/courtscheduler-hermes/main"
DATA_DIR="/volume2/docker/hermes/_data"
HERMES_DIR="/volume2/docker/hermes"
COMPOSE_FILE="$HERMES_DIR/docker-compose.yaml"
HERMES_UID=10000

# ── helpers ───────────────────────────────────────────────────────────────────
# always_fetch: overwrite destination on every deploy
always_fetch() {
  local file="$1" dst="$2"
  echo "[fetch] $file → $dst"
  curl -fsSL "$REPO_RAW/$file" -o "$dst"
}

# seed_fetch: only download if the destination doesn't exist yet
seed_fetch() {
  local file="$1" dst="$2" note="${3:-}"
  if [ ! -f "$dst" ]; then
    echo "[seed]  $file → $dst${note:+ ($note)}"
    curl -fsSL "$REPO_RAW/$file" -o "$dst"
  else
    echo "[skip]  $file — already exists on NAS (not overwritten)"
  fi
}

# ── 1. Sync files ─────────────────────────────────────────────────────────────

# SOUL.md and docker-compose.yaml are always deployed from the repo
always_fetch "SOUL.md"           "$DATA_DIR/SOUL.md"
always_fetch "docker-compose.yaml" "$COMPOSE_FILE"

# Seed-only: downloaded once, then you fill in real values on the NAS
seed_fetch "AGENTS.md"            "$DATA_DIR/AGENTS.md"            "edit phone numbers after seeding"
seed_fetch "config.yaml"          "$DATA_DIR/config.yaml"          "edit WhatsApp group ID after seeding"
seed_fetch "player_skills.json"   "$DATA_DIR/player_skills.json"
seed_fetch "badminton_state.json" "$DATA_DIR/badminton_state.json"

# ── 2. Seed .env if missing (holds API_SERVER_KEY for docker-compose) ─────────
ENV_FILE="$HERMES_DIR/.env"
if [ ! -f "$ENV_FILE" ]; then
  curl -fsSL "$REPO_RAW/.env.example" -o "$ENV_FILE"
  echo ""
  echo "⚠️  Created $ENV_FILE from .env.example."
  echo "    Set a real API_SERVER_KEY before the container starts:"
  echo "    vi $ENV_FILE"
  echo ""
fi

# ── 3. Fix ownership (Hermes reads/writes files as UID 10000) ─────────────────
echo "[chown] $DATA_DIR → $HERMES_UID:$HERMES_UID"
sudo chown -R "$HERMES_UID:$HERMES_UID" "$DATA_DIR"

# ── 4. Full restart (clears session memory — don't use 'restart') ─────────────
echo "[docker] Stopping hermes-agent..."
sudo docker compose -f "$COMPOSE_FILE" down

echo "[docker] Starting hermes-agent..."
sudo docker compose -f "$COMPOSE_FILE" up -d

echo ""
echo "[done] Deploy complete. Tail logs: sudo docker logs -f hermes-agent"
