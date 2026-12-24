#!/usr/bin/env bash
set -euo pipefail

REPO_URL="https://github.com/YotaGod/bluorc"
BLUORC_RAW_BASE="${BLUORC_RAW_BASE:-https://raw.githubusercontent.com/YotaGod/bluorc/main}"

SKILLS_ARG=""
SKILLS_EXPLICIT=false
SCOPE="global"
AGENT="all"
DRY_RUN=false
UPGRADE=false
NO_PROMPT=false

if [[ -t 1 ]]; then
  C_RESET="\033[0m"
  C_BOLD="\033[1m"
  C_CYAN="\033[36m"
  C_GREEN="\033[32m"
  C_BLUE="\033[34m"
  C_YELLOW="\033[33m"
  C_RED="\033[31m"
else
  C_RESET=""
  C_BOLD=""
  C_CYAN=""
  C_GREEN=""
  C_BLUE=""
  C_YELLOW=""
  C_RED=""
fi

log_info()    { printf "${C_BLUE}[info]${C_RESET} %s\n" "$1"; }
log_ok()      { printf "${C_GREEN}[ok]${C_RESET}   %s\n" "$1"; }
log_skip()    { printf "${C_YELLOW}[skip]${C_RESET} %s\n" "$1"; }
log_dry()     { printf "${C_CYAN}[dry]${C_RESET}  %s\n" "$1"; }
log_err()     { printf "${C_RED}[err]${C_RESET}  %s\n" "$1" >&2; }

usage() {
  cat <<EOF
BluOrc v1.0.0 — Unified Installer for the blu Ecosystem (Linux/macOS)

Usage:
  curl -fsSL ${BLUORC_RAW_BASE}/install.sh | bash
  curl -fsSL ${BLUORC_RAW_BASE}/install.sh | bash -s -- [options]
  ./install.sh [options]

Options:
  --skills <recommended|all|none|bluarc,blupaw,...>
      Skills to install alongside bluorc.
      If omitted, installs bluorc first and suggests recommended/optional blu skills.
      'recommended' installs bluorc + all recommended skills (skips optional like bluwus).
      'all' installs bluorc + all active skills (recommended + optional).
  --scope <project|global>
      Install into current project or user home (default: global)
  --agent <all|codex|claude|antigravity>
      Target AI agent skill directory (default: all)
  --dry-run
      Preview registry resolution, skill selection, and target paths without writing
  --upgrade
      Overwrite existing blu* skill directories and clean stale files
  --no-prompt
      Skip interactive follow-up prompt (useful for CI/automation)
  --help, -h
      Show this help message

Available Skills:
  [recommended] bluarc               — Memetakan struktur & arsitektur proyek agar AI paham konteks tanpa membaca ulang seluruh file (hemat token).
  [recommended] bluger               — Mencari akar masalah (root cause) saat ada bug atau tes gagal dan memperbaikinya tanpa merusak fitur lain.
  [recommended] blupaw               — Menguji tampilan, tombol, dan alur pengguna secara otomatis (Web, Desktop, Mobile).
  [recommended] bluapi               — Menguji seluruh endpoint backend/API, validasi input, dan keamanan autentikasi.
  [recommended] antislop             — Filter wajib anti-AI-slop untuk desain UI, copywriting, dan komentar kode (by miqdadbadjuber).
  [recommended] antislop-ui          — Pendalaman anti-slop untuk UI & visual: warna, layout, komponen, motion, performa web.
  [recommended] antislop-copywriting — Pendalaman anti-slop untuk copy & teks: headline, CTA, tone, anti-pola tulisan AI.
  [recommended] antislop-human       — Pendalaman anti-slop untuk aksesibilitas manusia: kontras WCAG, keyboard, focus, state.
  [recommended] antislop-layoutmobile— Pendalaman anti-slop untuk layout responsif & mobile: breakpoint, grid, overflow, tap target.
  [recommended] antislop-code        — Kebersihan komentar kode: hapus komentar AI-slop generik tanpa mengubah logika kode.
  [optional]    bluwus               — Menjaga database Supabase free-tier tetap aktif otomatis setiap hari via GitHub Actions.
  [optional]    antislop-pixel       — Reproduksi UI 1:1 atau ekstraksi design.md terukur dari screenshot/live link/rekaman layar.

Repository:
  ${REPO_URL}
EOF
}

require_value() {
  local flag="$1"
  local value="${2:-}"
  if [[ -z "$value" || "$value" == --* ]]; then
    log_err "Missing value for $flag"
    usage
    exit 1
  fi
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --skills)
      require_value "$1" "${2:-}"
      SKILLS_ARG="$2"
      SKILLS_EXPLICIT=true
      shift 2
      ;;
    --skills=*)
      SKILLS_ARG="${1#*=}"
      SKILLS_EXPLICIT=true
      shift
      ;;
    --scope)
      require_value "$1" "${2:-}"
      SCOPE="$2"
      shift 2
      ;;
    --scope=*)
      SCOPE="${1#*=}"
      shift
      ;;
    --agent)
      require_value "$1" "${2:-}"
      AGENT="$2"
      shift 2
      ;;
    --agent=*)
      AGENT="${1#*=}"
      shift
      ;;
    --dry-run)
      DRY_RUN=true
      shift
      ;;
    --upgrade)
      UPGRADE=true
      shift
      ;;
    --no-prompt)
      NO_PROMPT=true
      shift
      ;;
    --help|-h)
      usage
      exit 0
      ;;
    *)
      log_err "Unknown option: $1"
      usage
      exit 1
      ;;
  esac
done

case "$SCOPE" in
  project|global) ;;
  *)
    log_err "Invalid --scope '$SCOPE'. Must be 'project' or 'global'."
    exit 1
    ;;
esac

case "$AGENT" in
  all|codex|claude|antigravity) ;;
  *)
    log_err "Invalid --agent '$AGENT'. Must be 'all', 'codex', 'claude', or 'antigravity'."
    exit 1
    ;;
esac

SCRIPT_DIR=""
if [[ -n "${BASH_SOURCE[0]:-}" && -f "${BASH_SOURCE[0]}" ]]; then
  SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" 2>/dev/null && pwd || true)"
fi

TMP_ROOT="$(mktemp -d)"
cleanup() {
  rm -rf "$TMP_ROOT"
}
trap cleanup EXIT

download_file() {
  local url="$1"
  local dest="$2"
  if command -v curl >/dev/null 2>&1; then
    curl -fsSL "$url" -o "$dest"
  elif command -v wget >/dev/null 2>&1; then
    wget -q "$url" -O "$dest"
  else
    log_err "Neither curl nor wget is available."
    return 1
  fi
}

# Resolve registry.json (local first unless BLUORC_FORCE_REMOTE=1)
REGISTRY_FILE=""
REGISTRY_SOURCE=""
if [[ "${BLUORC_FORCE_REMOTE:-0}" != "1" ]]; then
  for cand in "${SCRIPT_DIR:+$SCRIPT_DIR/registry.json}" "$(pwd)/registry.json"; do
    if [[ -n "$cand" && -f "$cand" ]]; then
      REGISTRY_FILE="$cand"
      REGISTRY_SOURCE="local ($cand)"
      break
    fi
  done
fi

if [[ -z "$REGISTRY_FILE" ]]; then
  REGISTRY_FILE="$TMP_ROOT/registry.json"
  REGISTRY_URL="${BLUORC_RAW_BASE}/registry.json"
  if ! download_file "$REGISTRY_URL" "$REGISTRY_FILE"; then
    log_err "Failed to load registry.json from $REGISTRY_URL"
    exit 1
  fi
  REGISTRY_SOURCE="remote ($REGISTRY_URL)"
fi

# Parse registry.json into tab-separated records:
# kind | id | status | recommendation | rec_note | repo | branch | raw_base | path | aliases_csv | files_csv | description
parse_registry() {
  local reg_path="$1"
  if command -v python3 >/dev/null 2>&1; then
    python3 - "$reg_path" <<'PY'
import json, sys
with open(sys.argv[1], "r", encoding="utf-8") as f:
    data = json.load(f)

def clean(val):
    return (val or "").replace("\t", " ").replace("\n", " ").replace("\r", " ")

def emit(kind, item):
    aliases = ",".join(item.get("local_aliases") or [item["id"]])
    files = ",".join(item.get("files") or [])
    fields = [
        kind,
        item.get("id", ""),
        item.get("status", "active" if kind == "orchestrator" else "inactive"),
        item.get("recommendation") or ("core" if kind == "orchestrator" else "optional"),
        clean(item.get("recommendation_note") or item.get("description")),
        item.get("repo") or "",
        item.get("branch") or "main",
        item.get("raw_base") or "",
        item.get("path") or "",
        aliases,
        files,
        clean(item.get("description")),
    ]
    print("\t".join(fields))

if "orchestrator" in data:
    emit("orchestrator", data["orchestrator"])
for s in data.get("skills", []):
    emit("skill", s)
PY
  elif command -v node >/dev/null 2>&1; then
    node -e '
const fs = require("fs");
const data = JSON.parse(fs.readFileSync(process.argv[1], "utf8"));
const clean = (v) => (v || "").replace(/[\t\r\n]+/g, " ");
function emit(kind, item) {
  const aliases = (item.local_aliases || [item.id]).join(",");
  const files = (item.files || []).join(",");
  console.log([
    kind,
    item.id || "",
    item.status || (kind === "orchestrator" ? "active" : "inactive"),
    item.recommendation || (kind === "orchestrator" ? "core" : "optional"),
    clean(item.recommendation_note || item.description),
    item.repo || "",
    item.branch || "main",
    item.raw_base || "",
    item.path || "",
    aliases,
    files,
    clean(item.description)
  ].join("\t"));
}
if (data.orchestrator) emit("orchestrator", data.orchestrator);
for (const s of (data.skills || [])) emit("skill", s);
' "$reg_path"
  elif command -v jq >/dev/null 2>&1; then
    jq -r '
      (["orchestrator", .orchestrator.id, "active", "core", (.orchestrator.description // ""), (.orchestrator.repo // ""), (.orchestrator.branch // "main"), (.orchestrator.raw_base // ""), (.orchestrator.path // ""), ((.orchestrator.local_aliases // [.orchestrator.id]) | join(",")), ((.orchestrator.files // []) | join(",")), (.orchestrator.description // "")] | @tsv),
      (.skills[] | ["skill", .id, .status, (.recommendation // "optional"), (.recommendation_note // .description // ""), (.repo // ""), (.branch // "main"), (.raw_base // ""), (.path // ""), ((.local_aliases // [.id]) | join(",")), ((.files // []) | join(",")), (.description // "")] | @tsv)
    ' "$reg_path"
  else
    log_err "python3, node, or jq is required to parse registry.json."
    exit 1
  fi
}

declare -A SKILL_KIND SKILL_STATUS SKILL_REC SKILL_REC_NOTE SKILL_REPO SKILL_BRANCH SKILL_RAW SKILL_PATH SKILL_ALIASES SKILL_FILES SKILL_DESC
ALL_ACTIVE_IDS=()
RECOMMENDED_IDS=()
OPTIONAL_IDS=()
ORCH_ID="bluorc"

while IFS=$'\t' read -r kind id status rec rec_note repo branch raw_base path aliases files desc; do
  [[ -z "$id" ]] && continue
  SKILL_KIND["$id"]="$kind"
  SKILL_STATUS["$id"]="$status"
  SKILL_REC["$id"]="$rec"
  SKILL_REC_NOTE["$id"]="$rec_note"
  SKILL_REPO["$id"]="$repo"
  SKILL_BRANCH["$id"]="$branch"
  SKILL_RAW["$id"]="$raw_base"
  SKILL_PATH["$id"]="$path"
  SKILL_ALIASES["$id"]="$aliases"
  SKILL_FILES["$id"]="$files"
  SKILL_DESC["$id"]="$desc"

  if [[ "$kind" == "orchestrator" ]]; then
    ORCH_ID="$id"
  elif [[ "$status" == "active" ]]; then
    ALL_ACTIVE_IDS+=("$id")
    if [[ "$rec" == "recommended" ]]; then
      RECOMMENDED_IDS+=("$id")
    else
      OPTIONAL_IDS+=("$id")
    fi
  fi
done < <(parse_registry "$REGISTRY_FILE" | tr -d '\r')

SELECTED_IDS=("$ORCH_ID")

is_in_selected() {
  local cand="$1"
  local existing
  for existing in "${SELECTED_IDS[@]}"; do
    [[ "$existing" == "$cand" ]] && return 0
  done
  return 1
}

add_unique_skill() {
  local cand="$1"
  is_in_selected "$cand" || SELECTED_IDS+=("$cand")
}

resolve_skill_selection() {
  local spec="$1"
  local lower
  lower="$(printf '%s' "$spec" | tr '[:upper:]' '[:lower:]')"
  if [[ "$lower" == "all" ]]; then
    for id in "${ALL_ACTIVE_IDS[@]}"; do
      add_unique_skill "$id"
    done
  elif [[ "$lower" == "recommended" ]]; then
    for id in "${RECOMMENDED_IDS[@]}"; do
      add_unique_skill "$id"
    done
  elif [[ "$lower" == "none" || "$lower" == "bluorc" || -z "$lower" ]]; then
    :
  else
    IFS=',' read -ra REQ_LIST <<< "$spec"
    for raw_item in "${REQ_LIST[@]}"; do
      local item
      item="$(printf '%s' "$raw_item" | tr -d '[:space:]' | tr '[:upper:]' '[:lower:]')"
      [[ -z "$item" ]] && continue
      if [[ -z "${SKILL_STATUS[$item]:-}" || "${SKILL_STATUS[$item]}" != "active" ]]; then
        log_err "Unknown skill '$item'. Available skills: ${ALL_ACTIVE_IDS[*]}"
        return 1
      fi
      add_unique_skill "$item"
    done
  fi
}

if [[ "$SKILLS_EXPLICIT" == true ]]; then
  resolve_skill_selection "$SKILLS_ARG"
else
  SKILLS_ARG="bluorc"
  resolve_skill_selection "bluorc"
fi

printf "\n${C_CYAN}${C_BOLD}BluOrc v1.0.0 — Ecosystem Installer${C_RESET}\n"
log_info "Registry: $REGISTRY_SOURCE"
log_info "Scope:    $SCOPE | Agent: $AGENT | DryRun: $DRY_RUN | Upgrade: $UPGRADE"
log_info "Selected: ${SELECTED_IDS[*]}"
printf "\n"

get_targets_for_skill() {
  local skill_id="$1"
  local targets=()
  if [[ "$SCOPE" == "project" ]]; then
    case "$AGENT" in
      all)
        targets+=(".agents/skills/$skill_id")
        [[ -d ".codex" ]] && targets+=(".codex/skills/$skill_id")
        [[ -d ".claude" ]] && targets+=(".claude/skills/$skill_id")
        [[ -d ".agent" ]] && targets+=(".agent/skills/$skill_id")
        ;;
      codex)
        targets+=(".codex/skills/$skill_id")
        ;;
      claude)
        targets+=(".claude/skills/$skill_id")
        ;;
      antigravity)
        targets+=(".agent/skills/$skill_id")
        ;;
    esac
  else
    case "$AGENT" in
      all)
        targets+=("$HOME/.agents/skills/$skill_id")
        targets+=("$HOME/.codex/skills/$skill_id")
        targets+=("$HOME/.claude/skills/$skill_id")
        targets+=("$HOME/.gemini/antigravity/skills/$skill_id")
        ;;
      codex)
        targets+=("$HOME/.codex/skills/$skill_id")
        ;;
      claude)
        targets+=("$HOME/.claude/skills/$skill_id")
        ;;
      antigravity)
        targets+=("$HOME/.gemini/antigravity/skills/$skill_id")
        ;;
    esac
  fi
  printf '%s\n' "${targets[@]}"
}

find_local_skill_dir() {
  local skill_id="$1"
  [[ "${BLUORC_FORCE_REMOTE:-0}" == "1" ]] && return 1

  local rel_path="${SKILL_PATH[$skill_id]}"
  if [[ "$skill_id" == "$ORCH_ID" ]]; then
    for cand in "${SCRIPT_DIR:+$SCRIPT_DIR/$rel_path}" "$(pwd)/$rel_path"; do
      if [[ -n "$cand" && -f "$cand/SKILL.md" ]]; then
        printf '%s\n' "$cand"
        return 0
      fi
    done
    return 1
  fi

  IFS=',' read -ra aliases <<< "${SKILL_ALIASES[$skill_id]}"
  local roots=()
  [[ -n "${BLUORC_LOCAL_ROOT:-}" ]] && roots+=("$BLUORC_LOCAL_ROOT")
  [[ -n "$SCRIPT_DIR" ]] && roots+=("$(cd "$SCRIPT_DIR/.." 2>/dev/null && pwd || true)")
  roots+=("$(cd "$(pwd)/.." 2>/dev/null && pwd || true)")

  local root alias cand
  for root in "${roots[@]}"; do
    [[ -z "$root" ]] && continue
    for alias in "${aliases[@]}"; do
      cand="$root/$alias/$rel_path"
      if [[ -f "$cand/SKILL.md" ]]; then
        printf '%s\n' "$cand"
        return 0
      fi
    done
  done
  return 1
}

stage_skill_files() {
  local skill_id="$1"
  local stage_dir="$TMP_ROOT/stage-$skill_id"
  rm -rf "$stage_dir"
  mkdir -p "$stage_dir"

  local local_dir=""
  if local_dir="$(find_local_skill_dir "$skill_id")"; then
    cp -R "$local_dir/." "$stage_dir/"
    if [[ ! -s "$stage_dir/SKILL.md" ]]; then
      log_err "Local skill directory missing SKILL.md: $local_dir"
      return 1
    fi
    printf 'local (%s)' "$local_dir"
    return 0
  fi

  local repo="${SKILL_REPO[$skill_id]}"
  local branch="${SKILL_BRANCH[$skill_id]}"
  local raw_base="${SKILL_RAW[$skill_id]}"
  local rel_path="${SKILL_PATH[$skill_id]}"
  local files_csv="${SKILL_FILES[$skill_id]}"

  if [[ "$skill_id" == "$ORCH_ID" && -n "${BLUORC_RAW_BASE:-}" ]]; then
    raw_base="$BLUORC_RAW_BASE"
  fi

  if [[ "${BLUORC_PREFER_RAW:-0}" != "1" ]] && command -v git >/dev/null 2>&1 && [[ -n "$repo" ]]; then
    local clone_dir="$TMP_ROOT/clone-$skill_id"
    rm -rf "$clone_dir"
    if git clone --depth 1 --branch "$branch" --quiet "$repo" "$clone_dir" 2>/dev/null; then
      if [[ -f "$clone_dir/$rel_path/SKILL.md" ]]; then
        cp -R "$clone_dir/$rel_path/." "$stage_dir/"
        printf 'git (%s)' "$repo"
        return 0
      fi
    fi
  fi

  if [[ -n "$raw_base" && -n "$files_csv" ]]; then
    IFS=',' read -ra rel_files <<< "$files_csv"
    local rf dest_file url
    for rf in "${rel_files[@]}"; do
      [[ -z "$rf" ]] && continue
      dest_file="$stage_dir/$rf"
      mkdir -p "$(dirname "$dest_file")"
      url="${raw_base}/${rel_path}/${rf}"
      if ! download_file "$url" "$dest_file"; then
        log_err "Failed to download $url"
        return 1
      fi
    done
    if [[ -s "$stage_dir/SKILL.md" ]]; then
      printf 'remote (%s)' "$raw_base"
      return 0
    fi
  fi

  log_err "Could not fetch skill '$skill_id' from local or remote sources."
  return 1
}

is_skill_owned_dir() {
  local dir="$1"
  local skill_id="$2"
  [[ -f "$dir/SKILL.md" ]] && grep -qE "^name:[[:space:]]*${skill_id}[[:space:]]*$" "$dir/SKILL.md"
}

dir_has_entries() {
  local dir="$1"
  [[ -d "$dir" ]] && [[ -n "$(ls -A "$dir" 2>/dev/null)" ]]
}

install_skill() {
  local skill_id="$1"
  local local_dir="" source_desc="" stage_dir=""

  if [[ "$DRY_RUN" == true ]]; then
    if local_dir="$(find_local_skill_dir "$skill_id")"; then
      source_desc="local ($local_dir)"
    else
      source_desc="remote (${SKILL_REPO[$skill_id]})"
    fi
    log_info "Skill '$skill_id' — ${SKILL_DESC[$skill_id]}"
    printf "       source: %s\n" "$source_desc"
    while IFS= read -r target_dir; do
      [[ -z "$target_dir" ]] && continue
      if is_skill_owned_dir "$target_dir" "$skill_id" && [[ "$UPGRADE" == false ]]; then
        log_skip "  $target_dir already installed (use --upgrade to overwrite)"
      else
        log_dry "  install $skill_id -> $target_dir"
      fi
    done < <(get_targets_for_skill "$skill_id")
    return 0
  fi

  source_desc="$(stage_skill_files "$skill_id")"
  stage_dir="$TMP_ROOT/stage-$skill_id"
  log_info "Skill '$skill_id' — ${SKILL_DESC[$skill_id]}"
  printf "       source: %s\n" "$source_desc"

  while IFS= read -r target_dir; do
    [[ -z "$target_dir" ]] && continue

    if [[ -e "$target_dir" && ! -d "$target_dir" ]]; then
      log_err "Target '$target_dir' exists and is not a directory."
      return 1
    fi

    if is_skill_owned_dir "$target_dir" "$skill_id" && [[ "$UPGRADE" == false ]]; then
      log_skip "  $target_dir already exists (use --upgrade to overwrite)"
      continue
    fi

    if dir_has_entries "$target_dir" && ! is_skill_owned_dir "$target_dir" "$skill_id"; then
      log_err "Refusing to overwrite non-empty directory '$target_dir' not owned by '$skill_id'."
      return 1
    fi

    local backup_dir=""
    if [[ -d "$target_dir" ]]; then
      backup_dir="$TMP_ROOT/backup-$skill_id-$(date +%s%N)"
      mkdir -p "$backup_dir"
      cp -R "$target_dir/." "$backup_dir/"
      rm -rf "$target_dir"
    fi

    if ! (mkdir -p "$target_dir" && cp -R "$stage_dir/." "$target_dir/"); then
      rm -rf "$target_dir"
      if [[ -n "$backup_dir" && -d "$backup_dir" ]]; then
        mkdir -p "$target_dir"
        cp -R "$backup_dir/." "$target_dir/"
      fi
      log_err "Failed to install '$skill_id' into '$target_dir'."
      return 1
    fi

    [[ -n "$backup_dir" ]] && rm -rf "$backup_dir"
    log_ok "  installed -> $target_dir"
  done < <(get_targets_for_skill "$skill_id")
}

sync_bluorc_block() {
  local file="$1"
  local skill_ref="$2"
  local block
  block=$(cat <<EOF
<!-- bluorc:start -->
## BluOrc — Ecosystem Orchestrator
- Before non-trivial coding, debugging, API, UI, or Supabase tasks, read \`${skill_ref}\` and follow its 5-step routing rules.
- **Anti-Slop Mandatory:** Whenever designing, building, editing, or reviewing UI/web, user-facing copy, accessibility, mobile layouts, code comments, or pixel clones, **always** load \`antislop\` (and matching \`antislop-*\` skills if installed) and pass its Delivery Gate before shipping.
- Skip heavy \`blu*\` workflow skills for minor typo/single-line edits, and never call a skill that is not installed.
<!-- bluorc:end -->
EOF
)

  if [[ "$DRY_RUN" == true ]]; then
    log_dry "sync bluorc block in $file ($skill_ref)"
    return 0
  fi

  if [[ -f "$file" ]]; then
    if grep -qF "<!-- bluorc:start -->" "$file"; then
      local block_file="$TMP_ROOT/block-$(basename "$file")"
      local tmp_file="$TMP_ROOT/sync-$(basename "$file")"
      printf '%s\n' "$block" > "$block_file"
      awk '
        NR == FNR { blk = (blk == "" ? $0 : blk "\n" $0); next }
        /<!-- bluorc:start -->/ { print blk; skip=1; next }
        /<!-- bluorc:end -->/ { skip=0; next }
        !skip { print }
      ' "$block_file" "$file" > "$tmp_file"
      cat "$tmp_file" > "$file"
    else
      printf '\n%s\n' "$block" >> "$file"
    fi
  else
    mkdir -p "$(dirname "$file")"
    printf '%s\n' "$block" > "$file"
  fi
  log_ok "synced $file"
}

show_installed_summary() {
  printf "\n${C_BOLD}Summary of Selected Skills:${C_RESET}\n"
  local id
  for id in "${SELECTED_IDS[@]}"; do
    printf "  - %-10s — %s\n" "$id" "${SKILL_DESC[$id]}"
  done
}

show_ecosystem_suggestions() {
  local all_selected=true
  local id
  for id in "${ALL_ACTIVE_IDS[@]}"; do
    if ! is_in_selected "$id"; then
      all_selected=false
      break
    fi
  done
  if [[ "$all_selected" == true ]]; then
    return 0
  fi

  printf "\n${C_BOLD}Available blu Ecosystem Skills:${C_RESET}\n"
  for id in "${ALL_ACTIVE_IDS[@]}"; do
    local tag_color="$C_YELLOW"
    local tag_label="[optional]   "
    if [[ "${SKILL_REC[$id]}" == "recommended" ]]; then
      tag_color="$C_GREEN"
      tag_label="[recommended]"
    fi
    local state=""
    if is_in_selected "$id"; then
      state=" [selected]"
    fi
    printf "  ${tag_color}%s${C_RESET} %-10s — %s%s\n" "$tag_label" "$id" "${SKILL_DESC[$id]}" "$state"
  done
}

show_followup_commands() {
  local all_selected=true
  local id
  for id in "${ALL_ACTIVE_IDS[@]}"; do
    if ! is_in_selected "$id"; then
      all_selected=false
      break
    fi
  done
  if [[ "$all_selected" == true ]]; then
    return 0
  fi

  local scope_flag=""
  [[ "$SCOPE" != "global" ]] && scope_flag=" --scope $SCOPE"
  local agent_flag=""
  [[ "$AGENT" != "all" ]] && agent_flag=" --agent $AGENT"

  printf "\n${C_BOLD}Install more blu skills anytime:${C_RESET}\n"
  printf "  # Install ALL active blu skills at once:\n"
  printf "  curl -fsSL %s/install.sh | bash -s -- --skills all%s%s\n" "$BLUORC_RAW_BASE" "$scope_flag" "$agent_flag"
  printf "  # Or install recommended skills only (%s):\n" "${RECOMMENDED_IDS[*]}"
  printf "  curl -fsSL %s/install.sh | bash -s -- --skills recommended%s%s\n" "$BLUORC_RAW_BASE" "$scope_flag" "$agent_flag"
}

for skill_id in "${SELECTED_IDS[@]}"; do
  install_skill "$skill_id"
done

if [[ "$SCOPE" == "project" ]]; then
  printf "\n"
  log_info "Syncing project agent instructions..."
  agents_ref=".agents/skills/bluorc/SKILL.md"
  if [[ "$AGENT" == "codex" || -f ".codex/skills/bluorc/SKILL.md" ]]; then
    [[ -f ".codex/skills/bluorc/SKILL.md" ]] && agents_ref=".codex/skills/bluorc/SKILL.md"
  elif [[ "$AGENT" == "antigravity" || -f ".agent/skills/bluorc/SKILL.md" ]]; then
    [[ -f ".agent/skills/bluorc/SKILL.md" ]] && agents_ref=".agent/skills/bluorc/SKILL.md"
  fi
  claude_ref=".claude/skills/bluorc/SKILL.md"
  if [[ "$AGENT" == "all" && ! -f "$claude_ref" ]]; then
    claude_ref="$agents_ref"
  fi

  if [[ "$AGENT" == "all" || "$AGENT" == "codex" || "$AGENT" == "antigravity" ]]; then
    sync_bluorc_block "AGENTS.md" "$agents_ref"
  fi
  if [[ "$AGENT" == "all" || "$AGENT" == "claude" ]]; then
    sync_bluorc_block "CLAUDE.md" "$claude_ref"
  fi
fi

show_installed_summary
# Show guided recommendations when additional blu skills haven't been selected yet
show_ecosystem_suggestions

# Interactive follow-up when bluorc was installed with default settings in a TTY
if [[ "$SKILLS_EXPLICIT" == false && "$DRY_RUN" == false && "$NO_PROMPT" == false && -t 0 && -t 1 ]]; then
  printf "\nInstall additional blu ecosystem skills now?\n"
  printf "  [1] Recommended (%s)\n" "${RECOMMENDED_IDS[*]}"
  printf "  [2] All active (includes optional: %s)\n" "${OPTIONAL_IDS[*]}"
  printf "  [3] Custom selection (comma-separated, e.g. bluarc,bluger)\n"
  printf "  [4] Skip for now (keep BluOrc only) [default: 4]\n"
  printf "Choice [1-4]: "
  read -r choice
  extra_spec=""
  case "$choice" in
    1) extra_spec="recommended" ;;
    2) extra_spec="all" ;;
    3)
      printf "Enter skill IDs (comma-separated): "
      read -r extra_spec
      ;;
    *) extra_spec="" ;;
  esac

  if [[ -n "$extra_spec" ]]; then
    PREV_COUNT=${#SELECTED_IDS[@]}
    resolve_skill_selection "$extra_spec"
    printf "\n"
    for (( idx=PREV_COUNT; idx<${#SELECTED_IDS[@]}; idx++ )); do
      install_skill "${SELECTED_IDS[$idx]}"
    done
    show_installed_summary
    show_ecosystem_suggestions
    show_followup_commands
  else
    show_followup_commands
  fi
else
  # Non-interactive or dry-run: print follow-up commands if skills remain unselected
  has_unselected=false
  for id in "${ALL_ACTIVE_IDS[@]}"; do
    if ! is_in_selected "$id"; then
      has_unselected=true
      break
    fi
  done
  if [[ "$has_unselected" == true ]]; then
    show_followup_commands
  fi
fi

printf "\n"
log_ok "Done ($REPO_URL)."
