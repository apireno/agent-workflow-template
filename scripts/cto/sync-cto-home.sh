#!/usr/bin/env bash
# sync-cto-home.sh — propagate TEMPLATE MECHANISM into a CTO-home repo (e.g. <project>-cto).
#
# THE MISSING LINK: push-to-repos.sh distributes dev-team mechanism (CLAUDE.devteam.md,
# settings, hooks) to DEV-TEAM repos. Nothing kept the CTO HOME (a clone of this template
# with its own private IP + history) in sync with template skill/script/persona updates —
# so CTO-home skills silently went stale. This is that sync.
#
# Copies ONLY mechanism: .claude/skills, .claude/hooks, scripts/, the persona DEFINITIONS
# (docs/personas/*.md), and the settings templates + CLAUDE.devteam.md.
# NEVER touches the CTO home's IP or instance state:
#   docs/architecture · docs/roadmap · docs/ideation · docs/sprints  (PRDs/ADRs/decisions)
#   docs/personas/context · docs/personas/concerns                   (project-authored)
#   CLAUDE.md (project-customized) · .cto/projects.yaml · .git
# No --delete: the target's own extra files are never removed, only matching files overwritten.
# The one exception is scripts/cto/retired-mechanism.txt: paths the template itself removed.
#
# HOME EDITS ARE KEPT (fleet report 2026-11-19: a sync silently reverted two home-local controls).
# Every --apply records the sha256 of each mechanism file as the template wrote it in
# <home>/.cto/template-sync.manifest. On the next sync a file whose content differs from BOTH that
# record and the incoming template was edited in the home: it is KEPT and listed as HOME-EDITED —
# upstream the change (a memo to the template team), or pass --overwrite-local to take the template's.
# Paths listed in <home>/.cto/project/home-owned.txt (one relative path per line) are never written.
#
# Dry-run by DEFAULT (shows what would change); pass --apply to write. Runnable from ANY cwd
# (see the TEMPLATE resolution below). After --apply: review `git -C <target> status`, then
# commit + push the CTO home.
#
# Usage:
#   scripts/cto/sync-cto-home.sh <cto-home-path>            # preview (dry-run)
#   scripts/cto/sync-cto-home.sh <cto-home-path> --apply    # write the files

set -uo pipefail
TARGET="${1:?usage: sync-cto-home.sh <cto-home-path> [--apply]}"
APPLY=0; OVERWRITE_LOCAL=0
for a in "${@:2}"; do case "$a" in --apply) APPLY=1 ;; --overwrite-local) OVERWRITE_LOCAL=1 ;; esac; done

# TEMPLATE is the tree we copy FROM, so it must come from THIS SCRIPT's location — never from
# the caller's cwd. `git rev-parse --show-toplevel` resolved the cwd repo, and the documented
# way to run a fleet sync is with cwd IN the CTO home; TEMPLATE then equalled TARGET and the
# script refused with "target is the template itself", an error naming the wrong cause
# (acme-cto, 2026-08-14, twice). Same anchoring class as the skills' CTO-home resolution:
# a path that means "where the mechanism lives" cannot be inferred from where the operator
# happens to stand. Guarded by scripts/cto/lint-skills.sh CHECK D.
TEMPLATE="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
[ -d "$TARGET" ] || { echo "ERROR: target not found: $TARGET"; exit 1; }
TARGET="$(cd "$TARGET" && pwd)"
if [ "$TARGET" = "$TEMPLATE" ]; then
  echo "ERROR: target and source are the same directory — nothing to sync."
  echo "  TARGET   : $TARGET   (from argument 1)"
  echo "  TEMPLATE : $TEMPLATE (from this script's own path: ${BASH_SOURCE[0]})"
  echo "  You are pointing the sync at the template itself. Name the CTO home instead, e.g."
  echo "    $0 /path/to/<project>-cto --apply"
  exit 1
fi
command -v rsync >/dev/null || { echo "ERROR: rsync not found."; exit 1; }

RS="-a --itemize-changes"; [ "$APPLY" = 0 ] && RS="$RS -n"
echo "TEMPLATE: $TEMPLATE"
echo "TARGET  : $TARGET   (CTO home)"
echo "MODE    : $([ "$APPLY" = 1 ] && echo '*** APPLY (writing) ***' || echo 'DRY-RUN (no writes)')"
echo "Itemized changes below ('>f' = file to copy/update; blank = nothing stale):"
echo

# ── Mechanism file list, home edits, home-owned paths ──────────────────────────────────────────
MANIFEST="$TARGET/.cto/template-sync.manifest"; OWNED="$TARGET/.cto/project/home-owned.txt"
mech_files() { # every mechanism path this sync writes, relative to the template root
  ( cd "$TEMPLATE" && { find .claude/skills .claude/hooks .claude/githooks scripts -type f 2>/dev/null
      ls docs/personas/*.md 2>/dev/null; find docs/*/_templates -type f 2>/dev/null
      for f in $SETTINGS_FILES; do [ -f "$f" ] && echo "$f"; done; } | sed 's#^\./##' | grep -v '/\.DS_Store$' | sort -u )
}
SETTINGS_FILES=".claude/settings.permissive.json .claude/settings.devteam.json.template .claude/settings.cto.json.template .claude/derived-artifacts.yaml.example .claude/land.yaml.example .cto/projects.yaml.example .cto/devteam-model.example .cto/model-budget.yaml.example .cto/settings-overlay.json.example CLAUDE.devteam.md"
KEEP_LIST="$(mktemp "${TMPDIR:-/tmp}/sync-keep.XXXXXX")"; KEEP_DIR="$(mktemp -d "${TMPDIR:-/tmp}/sync-keepd.XXXXXX")"
trap 'rm -rf "$KEEP_LIST" "$KEEP_DIR"' EXIT
mech_files | python3 -I -B -c '
import hashlib, os, sys
tpl, tgt, manifest, owned, overwrite = sys.argv[1:6]
h = lambda p: hashlib.sha256(open(p, "rb").read()).hexdigest()
rec = {}
if os.path.isfile(manifest):
    for line in open(manifest):
        parts = line.rstrip("\n").split("  ", 1)
        if len(parts) == 2: rec[parts[1]] = parts[0]
own = set()
if os.path.isfile(owned):
    own = {l.strip() for l in open(owned) if l.strip() and not l.startswith("#")}
for rel in (l.strip() for l in sys.stdin):
    t = os.path.join(tgt, rel)
    if not os.path.isfile(t): continue
    if rel in own: print("OWNED\t" + rel); continue
    if overwrite == "1" or rel not in rec: continue
    cur = h(t)
    if cur != rec[rel] and cur != h(os.path.join(tpl, rel)): print("EDITED\t" + rel)
' "$TEMPLATE" "$TARGET" "$MANIFEST" "$OWNED" "$OVERWRITE_LOCAL" > "$KEEP_LIST"
if [ -s "$KEEP_LIST" ]; then
  echo "== kept as the home has them (not overwritten) =="
  while IFS=$'\t' read -r why rel; do
    if [ "$why" = OWNED ]; then echo "    HOME-OWNED  $rel   (.cto/project/home-owned.txt)"
    else echo "    HOME-EDITED $rel   — changed here since the last sync; upstream it, or re-run with --overwrite-local"; fi
    mkdir -p "$KEEP_DIR/$(dirname "$rel")"; cp -p "$TARGET/$rel" "$KEEP_DIR/$rel"
  done < "$KEEP_LIST"
  echo
fi

CHANGES=0
sync_one() { # rsync wrapper that counts itemized lines
  local out; out=$(rsync $RS "$@" 2>/dev/null); printf '%s' "$out" | sed 's/^/    /'
  local n; n=$(printf '%s' "$out" | grep -cE '^[<>ch.][fdL]' || true); CHANGES=$((CHANGES+n))
}

# .claude/githooks: the ADR-002 pre-commit backstop push-to-repos.sh REQUIRES from its own tree.
for d in .claude/skills .claude/hooks .claude/githooks scripts; do
  [ -d "$TEMPLATE/$d" ] || continue
  echo "== $d/ =="; mkdir -p "$TARGET/$d" 2>/dev/null || true
  sync_one "$TEMPLATE/$d/" "$TARGET/$d/"
done

echo "== docs/personas/*.md (persona definitions only — context/ + concerns/ left alone) =="
mkdir -p "$TARGET/docs/personas" 2>/dev/null || true
for f in "$TEMPLATE"/docs/personas/*.md; do
  [ -f "$f" ] || continue
  sync_one "$f" "$TARGET/docs/personas/$(basename "$f")"
done

# Doc TEMPLATES are mechanism (the _templates/ dirs the project copies from), distinct from the
# CTO home's actual IP (real sprint dirs, ADRs, PRDs). Sync every docs/*/_templates/ dir; the
# IP siblings (docs/sprints/<sprint>, docs/architecture/decisions, docs/roadmap/prds, ...) are
# never matched because they aren't under a _templates/ path.
echo "== docs/*/_templates/ (sprint/qa/architecture/ideation doc templates — mechanism) =="
for tdir in "$TEMPLATE"/docs/*/_templates; do
  [ -d "$tdir" ] || continue
  rel="docs/$(basename "$(dirname "$tdir")")/_templates"
  mkdir -p "$TARGET/$rel" 2>/dev/null || true
  sync_one "$tdir/" "$TARGET/$rel/"
done

echo "== settings templates + CLAUDE.devteam.md =="
for f in .claude/settings.permissive.json .claude/settings.devteam.json.template .claude/settings.cto.json.template .claude/derived-artifacts.yaml.example .claude/land.yaml.example .cto/projects.yaml.example .cto/devteam-model.example .cto/model-budget.yaml.example .cto/settings-overlay.json.example CLAUDE.devteam.md; do
  [ -f "$TEMPLATE/$f" ] || continue
  sync_one "$TEMPLATE/$f" "$TARGET/$f"
done

echo "== retired mechanism (scripts/cto/retired-mechanism.txt) =="
while IFS= read -r rel; do
  case "$rel" in ''|'#'*) continue ;; esac
  [ -e "$TARGET/$rel" ] || continue
  cut -f2 "$KEEP_LIST" | grep -qxF "$rel" && continue
  CHANGES=$((CHANGES+1))
  if [ "$APPLY" = 1 ]; then rm -f "$TARGET/$rel" && echo "    removed $rel"; else echo "    would remove $rel"; fi
done < "$TEMPLATE/scripts/cto/retired-mechanism.txt"

if [ "$APPLY" = 1 ]; then
  # Put the kept files back (rsync wrote the template's copy over them), then record what the
  # template wrote so the NEXT sync can tell a home edit from a stale copy.
  while IFS=$'\t' read -r _ rel; do cp -p "$KEEP_DIR/$rel" "$TARGET/$rel"; done < "$KEEP_LIST"
  mkdir -p "$TARGET/.cto"
  ( cd "$TEMPLATE" && mech_files | while IFS= read -r rel; do printf '%s  %s\n' "$(shasum -a 256 "$rel" | cut -d' ' -f1)" "$rel"; done ) > "$MANIFEST"
  echo "    recorded $(wc -l < "$MANIFEST" | tr -d ' ') mechanism hashes in .cto/template-sync.manifest"
fi

echo
echo "Total stale/changed files: $CHANGES"
if [ "$APPLY" = 0 ]; then
  echo ">>> DRY-RUN — nothing written. Re-run with --apply to sync, then:"
  echo "    git -C \"$TARGET\" status   # review, then commit + push the CTO home"
else
  echo ">>> APPLIED. Review, then stage ONLY the mechanism paths — never 'git add -A' here:"
  echo "    git -C \"$TARGET\" status"
  echo "    git -C \"$TARGET\" add .claude scripts docs/personas CLAUDE.devteam.md .cto/template-sync.manifest"
  echo "    git -C \"$TARGET\" commit -m 'sync template mechanism' && git -C \"$TARGET\" push"
  echo "    (a CTO home usually has its own uncommitted IP in flight; -A sweeps it into your commit)"
fi
