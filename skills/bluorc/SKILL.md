---
name: bluorc
description: Token-efficient runtime orchestrator for the blu skill ecosystem. Checks installed blu* and antislop* skills, enforces antislop on UI/design/copy/code-comment tasks, loads bluarc architecture maps on structural changes, and routes debugging, UI, API, and Supabase tasks on demand.
license: MIT
metadata:
  version: "1.1.0"
  author: "bluorc"
---

# BluOrc — Runtime Orchestrator

Route tasks to the right `blu*` or `antislop*` skill only when needed. Never pre-load unused skills.

## Step 1 — Inventory Check
Before calling any skill, verify which `blu*` and `antislop*` folders actually exist in project (`.agents/skills/`, `.claude/skills/`, `.codex/skills/`, `.agent/skills/`) or global (`~/.agents/skills/`, `~/.claude/skills/`, `~/.codex/skills/`, `~/.gemini/antigravity/skills/`).
- Never invoke or assume a skill that is not installed.

## Step 2 — Skip Minor Edits (With Anti-Slop Exception)
If the task is only a typo, single-line tweak, or non-structural edit, skip heavy `blu*` workflow skills (`bluarc`, `bluger`, `blupaw`, `bluapi`).
- **Exception:** Never skip `antislop*` if the edit creates or modifies UI/design, user-facing copy, or code comments where generic AI patterns ("AI slop") could appear.

## Step 3 — Architecture First
When changing features, contracts, or structure, check if `bluarc` is installed:
- `bluarc` — Memetakan struktur & arsitektur proyek agar AI paham konteks tanpa membaca ulang seluruh file (hemat token).
- Read `blu-result/bluarc/codebase-map.md` (fallback: `.agents/codebase-map.md`) first and sync via `bluarc` after structural edits.

## Step 4 — Mandatory Anti-Slop Gate (UI, Design, Copy, Comments)
Whenever designing, generating, editing, or reviewing UI/web/interfaces, user-facing copy/prose, accessibility/contrast, mobile/responsive layouts, code comments, or pixel-clone/`design.md` extractions — or anything at risk of generic "AI slop" — **ALWAYS** load `antislop` (core) first, plus every matching installed `antislop-*` skill, before writing or delivering output:
- `antislop` — Core filter (40 rules, Two Usage Modes, Liveliness Toolkit, Mandatory Delivery Gate). Required first for any UI, copy, or code-comment surface.
- `antislop-ui` — Visual design, color, layout, components, motion, and web performance.
- `antislop-copywriting` — Headlines, CTAs, product/marketing prose, and anti-AI-writing patterns.
- `antislop-human` — Accessibility, WCAG contrast (`contrast-check.py`), keyboard navigation, focus, and UI states.
- `antislop-layoutmobile` — Responsive reflow across phone-to-desktop, breakpoints, overflow, and tap targets.
- `antislop-code` — Code comment hygiene (strip decorative/obvious AI-slop comments without touching code logic).
- `antislop-pixel` — 1:1 UI reproduction or measured `design.md` extraction from screenshots, live links, or screen recordings.

When `antislop` is active:
1. Follow its **Two Usage Modes** (Mode 1: During vs Mode 2: After).
2. Settle design direction (`DESIGN.md` or Design Read + dials) before building (R-37), ask before creating visual assets (R-23), and **never** deliver without passing its Delivery Gate.
3. Do **not** load `antislop` for pure backend, data, infrastructure, or test-only work (unless cleaning code comments via `antislop-code`).

## Step 5 — On-Demand Routing
Load ONLY the matching `SKILL.md` (and summarize clearly when listing skills to the user):
- `bluger` — Mencari akar masalah (*root cause*) saat ada bug atau tes gagal dan memperbaikinya tanpa merusak fitur lain. *(Verify fix with `blupaw`/`bluapi` if relevant.)*
- `blupaw` — Menguji tampilan, tombol, dan alur pengguna secara otomatis (Web, Desktop, Mobile).
- `bluapi` — Menguji seluruh endpoint backend/API, validasi input, dan keamanan autentikasi.
- `bluwus` — Menjaga database Supabase free-tier tetap aktif otomatis setiap hari via GitHub Actions. *(Optional: only for Supabase projects.)*
