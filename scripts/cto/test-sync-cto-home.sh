#!/usr/bin/env bash
# test-sync-cto-home.sh — sync keeps home edits and home-owned paths (fleet report 2026-11-19: a sync
# silently reverted two home-local controls). Offline: a copy of the template syncs into a temp home.
set -uo pipefail
T="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd -P)"
PASS=0; FAIL=0; ok(){ PASS=$((PASS+1)); echo "  ok   $1"; }; fail(){ FAIL=$((FAIL+1)); echo "  FAIL $1"; [ -n "${2:-}" ] && printf '%s\n' "$2" | tail -8 | sed 's/^/       | /'; return 0; }
W="$(mktemp -d "${TMPDIR:-/tmp}/synchome.XXXXXX")"; W="$(cd "$W" && pwd -P)"; trap 'rm -rf "$W"' EXIT
S="$W/tpl"; H="$W/acme-cto"; mkdir -p "$S" "$H"
rsync -a --exclude .git --exclude .cto "$T/" "$S/"
SYNC(){ bash "$S/scripts/cto/sync-cto-home.sh" "$H" "$@" 2>&1; }

OUT=$(SYNC --apply); [ -s "$H/.cto/template-sync.manifest" ] && grep -q '  scripts/cto/lane-watch.sh$' "$H/.cto/template-sync.manifest" \
  && ok "first --apply records a hash per mechanism file" || fail "manifest" "$OUT"

echo "# home-local control" >> "$H/scripts/cto/lane-watch.sh"
echo "# template change" >> "$S/scripts/cto/ci-watch.sh"
OUT=$(SYNC); echo "$OUT" | grep -q 'HOME-EDITED scripts/cto/lane-watch.sh' && tail -1 "$H/scripts/cto/lane-watch.sh" | grep -q 'home-local control' \
  && ok "dry-run names the home edit and writes nothing" || fail "dry-run" "$OUT"
OUT=$(SYNC --apply)
tail -1 "$H/scripts/cto/lane-watch.sh" | grep -q 'home-local control' && echo "$OUT" | grep -q 'HOME-EDITED scripts/cto/lane-watch.sh' \
  && ok "--apply keeps a file edited in the home since the last sync, and says so" || fail "kept" "$OUT"
tail -1 "$H/scripts/cto/ci-watch.sh" | grep -q 'template change' && ok "an unedited file still takes the template's change" || fail "normal update"
OUT=$(SYNC --apply); echo "$OUT" | grep -q 'HOME-EDITED scripts/cto/lane-watch.sh' && ok "the edit stays kept on later syncs until it is upstreamed" || fail "sticky" "$OUT"

cp "$H/scripts/cto/lane-watch.sh" "$S/scripts/cto/lane-watch.sh"
OUT=$(SYNC --apply); ! echo "$OUT" | grep -q 'HOME-EDITED' && ok "once the template carries the change, nothing is flagged" || fail "upstreamed" "$OUT"

mkdir -p "$H/.cto/project"; echo "scripts/cto/log-line.sh" > "$H/.cto/project/home-owned.txt"
echo "# ours" >> "$H/scripts/cto/log-line.sh"; echo "# theirs" >> "$S/scripts/cto/log-line.sh"
OUT=$(SYNC --apply --overwrite-local); tail -1 "$H/scripts/cto/log-line.sh" | grep -q '# ours' && echo "$OUT" | grep -q 'HOME-OWNED  scripts/cto/log-line.sh' \
  && ok "a home-owned path is never written, even with --overwrite-local" || fail "owned" "$OUT"

echo "# drift" >> "$H/scripts/cto/fleet-repos.sh"; SYNC --apply >/dev/null
OUT=$(SYNC --apply --overwrite-local); ! grep -q '# drift' "$H/scripts/cto/fleet-repos.sh" && ok "--overwrite-local takes the template's copy of a home edit" || fail "overwrite" "$OUT"

echo ""; echo "sync-cto-home tests: $PASS passed, $FAIL failed"; [ "$FAIL" -eq 0 ]
