---
name: bluorc
description: Token-efficient runtime orchestrator for the blu skill ecosystem. Checks installed blu* skills, skips trivial edits, loads bluarc architecture maps on structural changes, and routes debugging, UI, API, and Supabase tasks on demand.
license: MIT
metadata:
  version: "1.0.0"
  author: "bluorc"
---

# BluOrc — Runtime Orchestrator

Route tasks to the right `blu*` skill only when needed. Never pre-load unused skills.

## Step 1 — Inventory Check
Before calling any `blu*` skill, verify which `blu*` folders actually exist in project (`.agents/skills/`, `.claude/skills/`, `.codex/skills/`, `.agent/skills/`) or global (`~/.agents/skills/`, `~/.claude/skills/`, `~/.codex/skills/`, `~/.gemini/antigravity/skills/`).
- Never invoke or assume a skill that is not installed.

## Step 2 — Skip Minor Edits
If the task is only a typo, text/copy tweak, comment, or minor styling edit, handle it directly without loading any `blu*` skill.

## Step 3 — Architecture First
When changing features, contracts, or structure, check if `bluarc` is installed.
- If present, read `blu-result/bluarc/codebase-map.md` (fallback: `.agents/codebase-map.md`) first and sync it via `bluarc` after structural edits.

## Step 4 — On-Demand Routing
Load ONLY the matching `SKILL.md`:
- **Bug, error, or failed test** → `bluger` (verify fix with `blupaw` or `bluapi` if relevant).
- **UI, browser, desktop, or mobile E2E test** → `blupaw`.
- **Endpoint, REST, or GraphQL API test** → `bluapi`.
- **Supabase free-tier keep-alive setup** → `bluwus`.
