# Badminton Group Context

This file is loaded by Hermes alongside SOUL.md. SOUL.md defines
*behavior*; this file defines the *static facts* the bot needs to
know about the group.

<!-- Edit the values below to match your setup. -->

## Session schedule

- **Game days**: Tuesday, Friday, Sunday
- **Game time**: 8:00 PM (local server time)
- **Registration opens**: 7:50 PM
- **Auto-schedule updates fire at**: 8:10 PM, 8:30 PM, 8:50 PM
- **Timezone**: Europe/Amsterdam

## Courts

- **MAX_COURTS**: 10
- **Players per court**: 4 (doubles)
- **Overflow players** go to the waiting list in sign-up order

## Admins

Only these phone numbers can run `!schedule` and `!courts N`:

| Phone (E.164, no `+`) | Name        |
|-----------------------|-------------|
| XXXXXXXXXXX           | AdminName1  |
| XXXXXXXXXXX           | AdminName2  |

<!-- Fill in real admin phone numbers (without leading +) on the NAS.
     This file is seeded once by deploy.sh and never overwritten. -->

The bot identifies admins by matching the **sender's phone number**
(not display name) against this list.

## Display name resolution

When formatting messages, the bot uses the sender's WhatsApp display
name. If a sender has no display name (rare), fall back to the last
4 digits of their phone, e.g. `Player-6789`.

## What the bot does NOT do

- Does not send marketing, reminders unrelated to badminton, or chat.
- Does not respond to non-command messages in the group.
- Does not DM players directly unless they DM the bot first AND are in
  the admin list.
- Does not modify the state file based on inferred intent — only
  explicit `!`-prefixed commands or the `AUTO-SCHEDULE` cron trigger.

## Command syntax — important

The bot's commands use a `!` prefix, NOT `/`:

| Use this | NOT this |
|----------|----------|
| `!in`         | `/in`        |
| `!out`        | `/out`       |
| `!who`        | `/who`       |
| `!schedule`   | `/schedule`  |
| `!courts 5`   | `/courts 5`  |

Hermes intercepts anything starting with `/` for its own built-in
commands (`/personality`, `/memory`, `/goal`, etc.) before the message
reaches the agent. The `!` prefix passes through.

## Operational notes

- State file: `/opt/data/badminton_state.json` (inside container) =
  `/volume2/docker/hermes/_data/badminton_state.json` (on host).
- Archived sessions: `/opt/data/badminton_state_<YYYY-MM-DD>.json`.
- Skills file: `/opt/data/player_skills.json` (inside container) =
  `/volume2/docker/hermes/_data/player_skills.json` (on host).
  Managed by admins via `!skill [Name] [Level]` — no manual editing needed.
- If the bot replies with `⚠️ State file error`, check the file's
  ownership: it must be readable/writable by UID 10000.