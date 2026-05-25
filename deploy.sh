#!/usr/bin/env bash
# deploy.sh — clone/pull from GitHub, sync files to Hermes data dir, restart container
# Run this on the Synology NAS as your own user (sudo access required for chown + docker).
set -euo pipefail

REPO_URL="https://github.com/ameshach/courtscheduler-hermes.git"
CLONE_DIR="/volume2/docker/hermes/repo"
DATA_DIR="/volume2/docker/hermes/_data"
HERMES_DIR="/volume2/docker/hermes"
COMPOSE_FILE="$HERMES_DIR/docker-compose.yaml"
HERMES_UID=10000

# ── 1. Clone or pull ──────────────────────────────────────────────────────────
if [ -d "$CLONE_DIR/.git" ]; then
  echo "[sync] Pulling latest from GitHub..."
  git -C "$CLONE_DIR" pull --ff-only
else
  echo "[sync] Cloning repo to $CLONE_DIR..."
  git clone "$REPO_URL" "$CLONE_DIR"
fi

# ── 2. Sync files ─────────────────────────────────────────────────────────────
# always_copy: overwrite on every deploy (tracked config we own)
always_copy() {
  local src="$CLONE_DIR/$1" dst="$2"
  [ -f "$src" ] && cp "$src" "$dst" && echo "[copy] $1 → $dst"
}

# seed_copy: only copy if the destination doesn't exist yet (live/secret data)
seed_copy() {
  local src="$CLONE_DIR/$1" dst="$2" label="${3:-}"
  if [ ! -f "$dst" ] && [ -f "$src" ]; then
    cp "$src" "$dst"
    echo "[seed] $1 → $dst${label:+ ($label)}"
  else
    [ -f "$dst" ] && echo "[skip] $1 — already exists on NAS (not overwritten)"
  fi
}

# SOUL.md is the bot logic — always deploy from repo
always_copy "SOUL.md" "$DATA_DIR/SOUL.md"

# docker-compose.yaml — infrastructure we own, always deploy
always_copy "docker-compose.yaml" "$COMPOSE_FILE"

# Seed-only files: fill placeholders on NAS, then they're never touched again
seed_copy "AGENTS.md"           "$DATA_DIR/AGENTS.md"           "edit phone numbers after seeding"
seed_copy "config.yaml"         "$DATA_DIR/config.yaml"         "edit group ID after seeding"
seed_copy "player_skills.json"  "$DATA_DIR/player_skills.json"
seed_copy "badminton_state.json" "$DATA_DIR/badminton_state.json"

# ── 3. Seed .env if missing (API key for docker-compose) ─────────────────────
ENV_FILE="$HERMES_DIR/.env"
if [ ! -f "$ENV_FILE" ]; then
  cp "$CLONE_DIR/.env.example" "$ENV_FILE"
  echo ""
  echo "⚠️  Created $ENV_FILE from .env.example."
  echo "    Edit it now and set a real API_SERVER_KEY before the container starts:"
  echo "    nano $ENV_FILE"
  echo ""
fi

# ── 4. Fix ownership (Hermes reads/writes files as UID 10000) ─────────────────
echo "[chown] $DATA_DIR → $HERMES_UID:$HERMES_UID"
sudo chown -R "$HERMES_UID:$HERMES_UID" "$DATA_DIR"

# ── 5. Full restart (clears session memory — don't use 'restart') ─────────────
echo "[docker] Stopping hermes-agent..."
sudo docker compose -f "$COMPOSE_FILE" down

echo "[docker] Starting hermes-agent..."
sudo docker compose -f "$COMPOSE_FILE" up -d

echo ""
echo "[done] Deploy complete. Tail logs: sudo docker logs -f hermes-agent"
