# Badminton Scheduler Bot — Project Handoff

> Drop this file into Claude Code (VS Code extension) or a new chat along
> with the other files in this folder. Read it first — it has everything
> needed to continue the work without re-explaining the project.

---

## TL;DR

WhatsApp bot managing badminton court bookings for a recurring group
session. Runs on **Nous Research's Hermes Agent**
(`nousresearch/hermes-agent:latest`) inside Docker on a Synology NAS.
Bot reads/writes a JSON state file and uses cron-fired `AUTO-SCHEDULE`
triggers at 8:10/8:30/8:50 PM on game nights (Tue/Fri/Sun).

**Current status**: Bot is live and working. Several bugs have been
fixed over two sessions. Remaining open items are listed at the bottom.

---

## User

- **Name**: Meshach (a.meshach@gmail.com)
- **Timezone**: Europe/Amsterdam
- **Hosting**: Synology NAS (path layout uses `/volume2/...`)
- **Cannot give SSH** — Claude must hand commands over for the user to
  run, then interpret pasted output
- **Style**: Technical, concise. Paste actual output rather than
  describing it. Give concrete commands, not abstract advice.

---

## Infrastructure

### Docker Compose

```yaml
version: '3.8'
services:
  hermes-agent:
    image: nousresearch/hermes-agent:latest
    container_name: hermes-agent
    restart: unless-stopped
    command: gateway run
    ports:
      - "8642:8642"   # Gateway API
      - "9119:9119"   # Management Dashboard
    environment:
      - API_SERVER_ENABLED=true
      - API_SERVER_HOST=0.0.0.0
      - API_SERVER_PORT=8642
      - API_SERVER_KEY=nas_hermes_secure_123   # ⚠️ should rotate
      - API_SERVER_CORS_ORIGINS=*               # ⚠️ wide-open
      - HERMES_DASHBOARD=1
      - HERMES_DASHBOARD_HOST=0.0.0.0
      - TZ=Europe/Amsterdam                     # ← add this if not present
      - WHATSAPP_ALLOWED_USERS=*
      - WHATSAPP_ALLOW_ALL_USERS=true
    volumes:
      - /volume2/docker/hermes/_data:/opt/data
    deploy:
      resources:
        limits:
          memory: 4g
networks:
  default:
    driver: bridge
```

### Key paths

| Inside container                   | On host (Synology)                                          |
|------------------------------------|-------------------------------------------------------------|
| `/opt/data/`                       | `/volume2/docker/hermes/_data/`                             |
| `/opt/data/SOUL.md`                | `/volume2/docker/hermes/_data/SOUL.md`                      |
| `/opt/data/AGENTS.md`              | `/volume2/docker/hermes/_data/AGENTS.md`                    |
| `/opt/data/config.yaml`            | `/volume2/docker/hermes/_data/config.yaml`                  |
| `/opt/data/badminton_state.json`   | `/volume2/docker/hermes/_data/badminton_state.json`         |
| `/opt/data/player_skills.json`     | `/volume2/docker/hermes/_data/player_skills.json`           |
| `/opt/data/cron/`                  | `/volume2/docker/hermes/_data/cron/`                        |

Container runs as **UID 10000**. All files must be `chown 10000:10000`
or Hermes silently falls back to defaults.

### config.yaml (relevant sections)

```yaml
model: claude-sonnet-4-6        # ← use Sonnet, NOT Haiku (see bugs below)
display:
  platforms:
    whatsapp:
      tool_progress: 'off'
      interim_assistant_messages: false
  runtime_footer:
    enabled: false
```

---

## Hermes Agent — key facts

- **SOUL.md** at `$HERMES_HOME/SOUL.md` = primary bot identity (slot #1
  of system prompt). Missing/unreadable → Hermes uses built-in default
  silently.
- **AGENTS.md** = static context file loaded alongside SOUL.md.
- **WhatsApp adapter** is session-based (internal bridge on port 3000
  inside the container). No external webhook — cannot intercept from
  outside.
- **Slash commands (`/...`) are intercepted by Hermes** before reaching
  the LLM. Bot uses `!` prefix instead.
- **Cron jobs** via `hermes cron` CLI or web dashboard at `:9119`.
- **Hermes conversation memory persists across `docker restart`**. Use
  `docker compose down && up` to fully clear.
- After any SOUL.md change: copy file → chown → full down/up.

---

## Files in this folder

| File                     | Purpose                                              | Deploy to                              |
|--------------------------|------------------------------------------------------|----------------------------------------|
| `SOUL.md`                | Bot identity + full command spec                     | `/opt/data/SOUL.md`                    |
| `AGENTS.md`              | Group facts: admins, schedule, courts, timezone      | `/opt/data/AGENTS.md`                  |
| `player_skills.json`     | Player skill levels (Advanced/Intermediate/Beginner) | `/opt/data/player_skills.json`         |
| `badminton_state.json`   | Session state (players, court_override, etc.)        | `/opt/data/badminton_state.json`       |
| `config.yaml.patch.yaml` | Snippets to merge into existing config.yaml          | Merge manually into `/opt/data/config.yaml` |
| `setup-cron-jobs.sh`     | Script to create 3 AUTO-SCHEDULE cron jobs           | Run inside container after filling GROUP_ID |
| `deploy.md`              | Step-by-step deploy + test guide                     | Reference only                         |
| `PROJECT.md`             | This file                                            | —                                      |

---

## Commands

All commands use `!` prefix. `/` is intercepted by Hermes itself.

| Command              | Who        | What it does                                               |
|----------------------|------------|------------------------------------------------------------|
| `!in`                | anyone     | Adds sender to roster by display name                      |
| `!out`               | anyone     | Removes sender from roster (fuzzy name match)              |
| `!add Name1, Name2`  | admin      | Adds guest players by name (comma-separated)               |
| `!who`               | anyone     | Shows current roster + waiting list                        |
| `!schedule`          | admin      | Generates court pairings, writes last_schedule_at          |
| `!courts N`          | admin      | Overrides court count to N (1–10), then recalculates       |
| `!default`           | admin      | Clears court override, restores auto ceil(N/4), recalculates |
| `!test`              | admin      | Read-only preview any day/time, prefixed 🧪 [TEST]         |
| `!live`              | admin      | Force live publish any day/time, writes last_schedule_at   |
| `!skill Name Level`  | admin      | Sets player skill level in player_skills.json              |
| `!reset`             | admin      | Clears players list, keeps skill levels                    |
| `AUTO-SCHEDULE`      | cron only  | Fires court update at 8:10/8:30/8:50 PM                    |

**`!test` vs `!live`**: `!test` is read-only preview (no state write,
🧪 prefix). `!live` is the real publish (writes state, no prefix).
Both work any day/time ignoring the game schedule.

---

## State files

### badminton_state.json

```json
{
  "date": "YYYY-MM-DD",
  "players": ["Name1", "Name2"],
  "court_override": null,
  "last_schedule_at": null
}
```

### player_skills.json

```json
{
  "players": {
    "Meshach A Chelladurai": "Advanced",
    "Delphin Mary": "Intermediate",
    "Aarthy Somasundaram": "Intermediate",
    "Suresh": "Intermediate",
    "Ramesh": "Intermediate",
    "Daphne": "Beginner",
    "Gopi": "Beginner",
    "Dhana": "Beginner"
  }
}
```

Valid levels: `Advanced`, `Intermediate`, `Beginner`.
Players not in this file are treated as `Intermediate`.
Admins update via `!skill [Name] [Level]` — no manual editing needed.

---

## Skill-based pairing algorithm

Courts = `ceil(players / 4)`, capped at MAX_COURTS (10), unless
`court_override` is set.

1. **Bucket by skill**: A=Advanced, B=Intermediate, C=Beginner
   (sign-up order within each bucket)
2. **Same-skill courts**: groups of 4 per bucket → labeled by tier
3. **Mixed courts**: combine all leftovers (A→B→C), fill courts of 4
4. **Singles fallback**: if exactly 2 players remain AND a court slot
   is free → pull the 2 highest-skill assigned players onto a Singles
   court; drop the 2 waiting players into the vacated spots
5. **Waiting list**: any remaining players
6. **Number courts** sequentially from 1, label tier in parentheses

Court format: `Player A & Player B vs Player C & Player D`
Singles format: `Player A vs Player B (Singles)`

---

## Known bugs and fixes applied

### 1. SOUL.md not loading (RESOLVED)
Files copied as root → owned by root, not UID 10000. Hermes silently
falls back to default identity.
**Fix**: `chown 10000:10000` all files in `/opt/data/`.

### 2. New commands not recognized after restart (RESOLVED)
Hermes conversation memory caches the old command list and survives
`docker restart`.
**Fix**: Always use `docker compose down && up` (not just restart) after
SOUL.md changes.

### 3. Bot narrating steps ("I'll add Sathya...", etc.) (PARTIALLY FIXED)
LLM narrating internal steps despite silent execution rules.
**Fix applied**: Added explicit banned-phrases list to SOUL.md hard rules.
Still monitor — if narration returns, the model may need to be Sonnet.

### 4. Bot responding to "in" / "I'm in" (no `!`) (FIXED in SOUL.md)
**Fix applied**: Explicit rule in SOUL.md: message must start with `!`.

### 5. Duplicate responses + state corruption (ACTIVE — HIGH PRIORITY)
**Root cause**: Haiku model returns empty text after tool calls. Hermes
detects the empty response and nudges the LLM to continue. The second
run re-reads state and may write a corrupted version, removing wrong
players (seen: Dhana removed without `!out`).
**Fix applied to SOUL.md**: "Reply text is mandatory after every write"
rule. Also added "One reply per command. Never repeat."
**Recommended fix**: Switch model from `claude-haiku-4-5-20251001` to
`claude-sonnet-4-6` in config.yaml. Haiku's smaller context handling
is unreliable for multi-tool sequences. Cost difference is ~$0.50/month
for a 40-player group — worth it.

### 6. `!out` failing when display name changed (FIXED in SOUL.md)
Naveen stored as "Naveen", but his current display name is "Naveen NL
Badminton". Exact match fails → "You weren't on the list."
**Fix applied**: `!out` now uses fuzzy matching: exact → contains →
reverse-contains, picks best match.

### 7. `! Out` with space/capital (WORKING)
Hermes normalizes the message before passing to LLM. The bot handles
it correctly.

---

## Open items (in priority order)

### HIGH — Do these now

1. **Switch model to `claude-sonnet-4-6`** in
   `/volume2/docker/hermes/_data/config.yaml`:
   ```yaml
   model: claude-sonnet-4-6
   ```
   This fixes the duplicate-response/state-corruption bug at the root.

2. **Deploy updated SOUL.md** (significant changes in this session):
   ```bash
   cp /path/SOUL.md /volume2/docker/hermes/_data/SOUL.md
   chown 10000:10000 /volume2/docker/hermes/_data/SOUL.md
   docker compose -f /volume2/docker/hermes/docker-compose.yml down
   docker compose -f /volume2/docker/hermes/docker-compose.yml up -d
   ```

3. **Replace placeholder admin numbers in AGENTS.md**:
   Currently `60123456789` and `60129876543`. Swap in real numbers.
   Bot identifies admins by phone number, not display name.

### MEDIUM — Before first real game session

4. **Set up cron jobs** for AUTO-SCHEDULE (8:10/8:30/8:50 PM Tue/Fri/Sun):
   ```bash
   # Get group ID first
   docker exec -it hermes-agent /opt/hermes/.venv/bin/hermes whatsapp groups
   # Then run setup script with GROUP_ID filled in
   ```

5. **Add `TZ=Europe/Amsterdam`** to docker-compose.yml environment block
   if not already there. Without it, cron jobs fire at UTC times.

6. **Verify skill levels** in player_skills.json — current entries are
   guessed. Admins should correct via `!skill [Name] [Level]` after deploy.

### LOW — Security (when stable)

7. Rotate `API_SERVER_KEY` from `nas_hermes_secure_123`
8. Restrict `API_SERVER_CORS_ORIGINS` from `*`
9. Replace `WHATSAPP_ALLOW_ALL_USERS=true` with specific phone numbers

---

## Useful commands

```bash
# Deploy files (run after any change)
chown 10000:10000 /volume2/docker/hermes/_data/SOUL.md
chown 10000:10000 /volume2/docker/hermes/_data/AGENTS.md
chown 10000:10000 /volume2/docker/hermes/_data/player_skills.json
chown 10000:10000 /volume2/docker/hermes/_data/badminton_state.json

# Full restart (clears session memory — use this, not just 'restart')
docker compose -f /volume2/docker/hermes/docker-compose.yml down
docker compose -f /volume2/docker/hermes/docker-compose.yml up -d

# Live logs
docker logs -f hermes-agent

# Check state file
cat /volume2/docker/hermes/_data/badminton_state.json

# Check skill levels
cat /volume2/docker/hermes/_data/player_skills.json

# Check file ownership (must be 10000:10000)
ls -la /volume2/docker/hermes/_data/

# What time does the container think it is?
docker exec hermes-agent date

# List cron jobs
docker exec hermes-agent /opt/hermes/.venv/bin/hermes cron list

# WhatsApp groups (to find group ID)
docker exec -it hermes-agent /opt/hermes/.venv/bin/hermes whatsapp groups

# Open Hermes shell inside container
docker exec -it hermes-agent /opt/hermes/.venv/bin/hermes
```

---

## Architectural decisions (don't redo these)

1. **No JSON in/out**. WhatsApp adapter is text-only. State is managed
   via a file the agent reads/writes itself.
2. **Commands use `!`, not `/`**. Hermes intercepts `/` before LLM sees it.
3. **State is a file**. More reliable than LLM conversation memory.
4. **Single-purpose bot**. Whole spec in SOUL.md as primary identity.
5. **Cron via CLI/dashboard**. `cron/jobs.json` schema isn't safely
   documented; use `hermes cron create` instead.
6. **No Python middleware**. WhatsApp bridge is internal to Hermes
   container (port 3000). Cannot intercept from outside without
   replacing the bridge entirely — not worth the complexity.
7. **Sonnet over Haiku**. Haiku returns empty after multi-tool calls,
   triggering Hermes nudge which causes double-writes and state
   corruption. ~$0.50/month premium is worth the reliability.