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
When changing features, contracts, or structure, check if `bluarc` is installed:
- `bluarc` — Memetakan struktur & arsitektur proyek agar AI paham konteks tanpa membaca ulang seluruh file (hemat token).
- Read `blu-result/bluarc/codebase-map.md` (fallback: `.agents/codebase-map.md`) first and sync via `bluarc` after structural edits.

## Step 4 — On-Demand Routing
Load ONLY the matching `SKILL.md` (and summarize clearly when listing skills to the user):
- `bluger` — Mencari akar masalah (*root cause*) saat ada bug atau tes gagal dan memperbaikinya tanpa merusak fitur lain. *(Verify fix with `blupaw`/`bluapi` if relevant.)*
- `blupaw` — Menguji tampilan, tombol, dan alur pengguna secara otomatis (Web, Desktop, Mobile).
- `bluapi` — Menguji seluruh endpoint backend/API, validasi input, dan keamanan autentikasi.
- `bluwus` — Menjaga database Supabase free-tier tetap aktif otomatis setiap hari via GitHub Actions. *(Optional: only for Supabase projects.)*
