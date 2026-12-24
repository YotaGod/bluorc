# BluOrc — Unified Entry Point for the `blu` Ecosystem

[![Version](https://img.shields.io/badge/version-1.0.0-blue.svg)](skills/bluorc/SKILL.md)
[![License: MIT](https://img.shields.io/badge/License-MIT-green.svg)](LICENSE)
[![Standard](https://img.shields.io/badge/Agent%20Skills-Open%20Standard-purple.svg)](skills/bluorc/SKILL.md)

**BluOrc** (`v1.0.0`) is the unified installer and token-efficient runtime orchestrator for the `blu` AI coding skill ecosystem. Instead of installing and loading every `blu*` skill manually, BluOrc provides a single installation entry point and a lightweight routing layer (`~250–350` tokens) that loads specialized skills strictly on demand.

---

## Quick Install (1-Line)

### Linux / macOS (Bash)

```bash
# 1. Install BluOrc first (prompts interactively or prints recommended & optional blu skills)
curl -fsSL https://raw.githubusercontent.com/YotaGod/bluorc/main/install.sh | bash

# 2. Install BluOrc + all recommended skills (skips optional skills like bluwus)
curl -fsSL https://raw.githubusercontent.com/YotaGod/bluorc/main/install.sh | bash -s -- --skills recommended

# 3. Install specific skills into the current project and sync AGENTS.md / CLAUDE.md
curl -fsSL https://raw.githubusercontent.com/YotaGod/bluorc/main/install.sh | bash -s -- --skills bluarc,bluger --scope project
```

### Windows (PowerShell)

```powershell
# 1. Install BluOrc first (prompts interactively or shows recommended & optional blu skills)
irm https://raw.githubusercontent.com/YotaGod/bluorc/main/install.ps1 | iex

# 2. Install BluOrc + all recommended skills into the current project
.\install.ps1 --skills recommended --scope project --agent all

# 3. Install all active skills (including optional bluwus for Supabase)
.\install.ps1 --skills all --scope global --agent all
```

---

## CLI Options

Both `install.sh` and `install.ps1` read [`registry.json`](registry.json) (falling back to local sibling repositories during offline/development use) and always install `skills/bluorc/` alongside your selected active skills.

| Flag | Values | Default | Description |
| --- | --- | --- | --- |
| `--skills` | `recommended`, `all`, `none`, `bluarc,blupaw,...` | *(guided)* | Skills to install alongside `bluorc`. When omitted, installs `bluorc` first and suggests remaining skills tagged `recommended` or `optional`. |
| `--scope` | `global`, `project` | `global` | Target user home directories or the current repository. |
| `--agent` | `all`, `codex`, `claude`, `antigravity` | `all` | Target AI coding agent directory layout. |
| `--dry-run` | flag | `false` | Preview registry resolution, skill selection, and target paths without writing. |
| `--upgrade` | flag | `false` | Safely overwrite existing `blu*` skill directories and remove stale files. |
| `--no-prompt` | flag | `false` | Skip interactive follow-up prompt (useful for CI/automation). |
| `--help` | flag | `false` | Show CLI usage and options. |

> **Project Scope Integration:** When `--scope project` is used, the installer non-destructively inserts or updates a compact `<!-- bluorc:start --> ... <!-- bluorc:end -->` block inside `AGENTS.md` and `CLAUDE.md` so agents automatically route through `bluorc`.

---

## Ecosystem Skill Registry

| Skill | Tier | Category | Description | Repository |
| --- | --- | --- | --- | --- |
| **`bluarc`** | `recommended` | Architecture | Memetakan struktur & arsitektur proyek agar AI paham konteks tanpa membaca ulang seluruh file (hemat token). | [YotaGod/bluArc](https://github.com/YotaGod/bluArc) |
| **`bluger`** | `recommended` | Debugging | Mencari akar masalah (*root cause*) saat ada bug atau tes gagal dan memperbaikinya tanpa merusak fitur lain. | [YotaGod/bluger](https://github.com/YotaGod/bluger) |
| **`blupaw`** | `recommended` | Testing | Menguji tampilan, tombol, dan alur pengguna secara otomatis (Web, Desktop, Mobile). | [YotaGod/blupaw](https://github.com/YotaGod/blupaw) |
| **`bluapi`** | `recommended` | Testing | Menguji seluruh endpoint backend/API, validasi input, dan keamanan autentikasi. | [YotaGod/bluapi](https://github.com/YotaGod/bluapi) |
| **`bluwus`** | `optional` | Infrastructure | Menjaga database Supabase free-tier tetap aktif otomatis setiap hari via GitHub Actions. *(Opsional: hanya jika pakai Supabase.)* | [YotaGod/bluwus](https://github.com/YotaGod/bluwus) |
| **`antislop`** | `recommended` | Quality / Filter | Filter wajib anti-AI-slop (40 aturan, Liveliness Toolkit, Delivery Gate) untuk desain UI, copywriting, dan komentar kode. | [miqdadbadjuber/anti-slop](https://github.com/miqdadbadjuber/anti-slop) |
| **`antislop-ui`** | `recommended` | Design | Pendalaman anti-slop untuk UI & visual: warna, layout, komponen, motion, dan performa web. | [miqdadbadjuber/anti-slop](https://github.com/miqdadbadjuber/anti-slop) |
| **`antislop-copywriting`** | `recommended` | Design | Pendalaman anti-slop untuk copy & teks: headline, CTA, tone, dan anti-pola tulisan AI. | [miqdadbadjuber/anti-slop](https://github.com/miqdadbadjuber/anti-slop) |
| **`antislop-human`** | `recommended` | Design | Pendalaman anti-slop untuk aksesibilitas manusia: kontras WCAG, navigasi keyboard, focus, dan state UI. | [miqdadbadjuber/anti-slop](https://github.com/miqdadbadjuber/anti-slop) |
| **`antislop-layoutmobile`** | `recommended` | Design | Pendalaman anti-slop untuk layout responsif & mobile: breakpoint, grid, overflow, dan tap target. | [miqdadbadjuber/anti-slop](https://github.com/miqdadbadjuber/anti-slop) |
| **`antislop-code`** | `recommended` | Quality | Kebersihan komentar kode: hapus komentar AI-slop yang generik/berlebihan tanpa mengubah logika kode. | [miqdadbadjuber/anti-slop](https://github.com/miqdadbadjuber/anti-slop) |
| **`antislop-pixel`** | `optional` | Design | Reproduksi UI 1:1 atau ekstraksi `design.md` terukur dari screenshot, live link, atau rekaman layar. | [miqdadbadjuber/anti-slop](https://github.com/miqdadbadjuber/anti-slop) |

---

## How Token-Efficient Orchestration Works

[`skills/bluorc/SKILL.md`](skills/bluorc/SKILL.md) acts as a compact runtime router rather than loading multi-kilobyte skill instructions upfront:

1. **Inventory Check:** Verifies which `blu*` and `antislop*` skills are actually installed in the active project or global directories. Never invokes a skill that is not installed.
2. **Skip Minor Edits (With Anti-Slop Exception):** Typo fixes and trivial non-structural tweaks bypass heavy `blu*` workflow skills, **except** `antislop*` still applies whenever the edit touches UI/design, user-facing copy, or code comments.
3. **Architecture First:** For feature or structural changes, checks for `bluarc` and reads `blu-result/bluarc/codebase-map.md` (or legacy `.agents/codebase-map.md`) before touching code.
4. **Mandatory Anti-Slop Gate:** Whenever designing, building, editing, or reviewing UI, copywriting, accessibility, mobile layouts, code comments, or pixel clones, **always** loads `antislop` (plus matching `antislop-*` skills), resolves its mode, settles direction (`DESIGN.md` / Design Read), and passes its Delivery Gate before shipping.
5. **On-Demand Routing:** Loads only the single `SKILL.md` required for the current task:
   - Bug, error, or failed test → `bluger` (verified via `blupaw` / `bluapi` when relevant)
   - Web, desktop, or mobile E2E UI test → `blupaw`
   - REST / GraphQL endpoint test → `bluapi`
   - Supabase free-tier keep-alive setup → `bluwus`

---

## Repository Structure

```text
bluorc/
├── registry.json           # Official blu ecosystem skill registry
├── skills/
│   └── bluorc/
│       └── SKILL.md        # Compact (~250–350 token) runtime orchestrator skill
├── install.sh              # Unified Linux/macOS Bash installer
├── install.ps1             # Unified Windows PowerShell installer
├── README.md               # Documentation & quick-start guide
├── LICENSE                 # MIT License
├── .gitattributes          # Cross-platform line-ending normalization
└── .gitignore              # Local artifact and OS exclusions
```

---

## License

Released under the [MIT License](LICENSE).
