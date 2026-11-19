#!/usr/bin/env bash
# lint-skills.sh [--apply] — regression guard for the three defect classes that broke skills
# in the field on 2026-08-13. All three were invisible until a skill was actually invoked.
#
#   CHECK A  quoted heredoc that interpolates a shell variable
#            `python3 - <<'PYEOF'` … `open('$CTO_REGISTRY')` — the quotes stop expansion, so
#            python receives the literal string "$CTO_REGISTRY" and dies with
#            FileNotFoundError on EVERY invocation. /sprint-status was dead this way, and
#            /peek carried the same bug undiagnosed. Pass values as ARGS instead:
#                python3 - "$CTO_REGISTRY" <<'PYEOF'   +   sys.argv[1]
#
#   CHECK B  CTO-home anchor drift
#            Every skill that reads fleet state must carry the canonical anchor block from
#            scripts/cto/_cto-home-anchor.sh verbatim. Hand-edited variants are how
#            $CLAUDE_PROJECT_DIR-only anchoring survived in six skills.
#
#   CHECK C  an unanchored `!` block
#            Each ```! block in a SKILL.md is a SEPARATE shell — variables do not carry over.
#            A later block referencing $ROOT/$CTO_REGISTRY without re-anchoring silently uses
#            an empty value. /sprint-status' second block did exactly this.
#
#   CHECK F  a bare MCP server in a settings allow-list (covers no tools since Claude Code 2.1.299)
#   CHECK H  a settings template without the blanket Bash allow or the never-uninvited ask list, or
#            a rule in both lists (CEO 2026-11-01: the conversation is the gate, the harness is lenient)
#   CHECK I  a `cd … && git commit|push|update-ref` chain in a recipe — use git -C <abs> (2026-11-04)
#   CHECK G  text telling a human to run a command as a sign-off (CEO ruling 2026-10-30: the CEO
#            approves in the CTO conversation and the CTO records the words; no gate makes the CEO
#            run a command, open a shell or retype a token). Mark a deliberate exception `lint-ok`.
#   CHECK E  a positional parameter inside a `!` block
#            The skill runtime rewrites every dollar-followed-by-digits token in the FILE with
#            the invocation's arguments before the shell runs — document-wide, no code-fence
#            awareness, no escape (a backslash renders it empty), comments and string literals
#            included. So a shell function's own positional parameter silently becomes argument
#            text, and awk's field references (dollar-1, dollar-3) become it too. The CTO-home
#            anchor block shipped with positional parameters and was broken from day one: it
#            tested a garbage path on every candidate, never matched, and every skill fell back
#            to the cwd repo while reporting success. Use named variables. Read arguments from
#            $ARGUMENTS, which is the supported form and is not affected.
#
# --apply rewrites the anchor block in place (CHECK B only); A, C and E are report-only because
# their fixes are not mechanical.
#
# Exit: 0 clean · 1 findings

set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(cd "$HERE/../.." && pwd)"
APPLY=0
[ "${1:-}" = "--apply" ] && APPLY=1

python3 - "$ROOT" "$APPLY" <<'PYEOF'
import os, re, sys

root, apply_mode = sys.argv[1], sys.argv[2] == "1"
ANCHOR = open(os.path.join(root, "scripts/cto/_cto-home-anchor.sh")).read().rstrip("\n")
ANCHOR_LINES = ANCHOR.split("\n")
BEGIN, END = ANCHOR_LINES[0], ANCHOR_LINES[-1]

# Variables that are MEANT to survive as literal text: they are consumed by something other
# than this shell (Claude Code expands $CLAUDE_PROJECT_DIR in settings.json hook commands;
# $ARGUMENTS is substituted by the skill harness before the shell ever runs; $DOMSHELL_TOKEN
# is read by the MCP client from the config file we are writing). Anything else inside a
# quoted heredoc is a bug unless the line carries a "literal-ok" marker.
LITERAL_OK = {"CLAUDE_PROJECT_DIR", "ARGUMENTS", "DOMSHELL_TOKEN"}

# Skills that legitimately anchor on the CURRENT repo, not the CTO home:
#   setup / new-project  bootstrap a clone BEFORE .cto/projects.yaml exists — requiring a
#                        CTO home would make first-run setup impossible.
#   arch-map, lane-check, qa-ux, the code-graph engine
#                        operate on the repo you are standing in, using that repo's own
#                        scripts/agentic + docs/personas (push-to-repos installs them).
EXEMPT = {"setup", "new-project", "arch-map", "lane-check", "qa-ux", "the code-graph engine"}

findings = []


def heredoc_scan(path, text):
    lines = text.split("\n")
    in_hd, tag, start, body = False, None, 0, []
    for i, l in enumerate(lines, 1):
        if not in_hd:
            # A comment cannot open a heredoc. Without this, prose ABOUT the bug — a comment
            # naming <<'PYEOF' and $CTO_REGISTRY in the same breath — reads as the bug.
            if l.lstrip().startswith("#"):
                continue
            m = re.search(r"<<-?\s*(['\"])([A-Za-z_][A-Za-z0-9_]*)\1", l)
            if m:
                in_hd, tag, start, body = True, m.group(2), i, []
        else:
            if l.strip() == tag:
                for j, b in enumerate(body, 1):
                    if "literal-ok" in b:
                        continue
                    for v in re.findall(r"\$\{?([A-Za-z_][A-Za-z0-9_]*)", b):
                        if v not in LITERAL_OK:
                            findings.append(
                                f"A  {path}:{start+j}  quoted heredoc <<'{tag}' interpolates ${v} "
                                f"-> python/awk receives the literal text. Pass it as an argument."
                            )
                in_hd = False
            else:
                body.append(l)


def bash_blocks(text):
    """(start_line, block_text) for each ```! fenced block."""
    out, lines, i = [], text.split("\n"), 0
    while i < len(lines):
        if lines[i].strip() == "```!":
            j, buf = i + 1, []
            while j < len(lines) and lines[j].strip() != "```":
                buf.append(lines[j]); j += 1
            out.append((i + 2, "\n".join(buf)))
            i = j
        i += 1
    return out


def strip_legacy(lines):
    """Remove the pre-2026-08-14 hand-written anchor: a '# CTO-HOME ANCHORING:' comment
    block, and any cd/CTO_REGISTRY lines left stranded directly under the canonical END.
    Line-based on purpose — a regex that swallows 'following comment lines' also swallows
    the canonical block's own header, which silently duplicated anchors on the first try."""
    out, i = [], 0
    while i < len(lines):
        if lines[i].startswith("# CTO-HOME ANCHORING:"):
            i += 1
            while i < len(lines) and lines[i].startswith("#") and lines[i] != BEGIN:
                i += 1
            continue
        out.append(lines[i]); i += 1

    res, j = [], 0
    while j < len(out):
        res.append(out[j])
        if out[j] == END:
            j += 1
            while j < len(out) and re.match(r'^(cd "\$ROOT"|CTO_REGISTRY=)', out[j]):
                j += 1
            continue
        j += 1
    return res


def insert_anchor(lines, require):
    """Replace each legacy `ROOT=` assignment with the canonical block, skipping any line
    that already sits inside an anchor block. `require` marks skills that read the fleet
    registry: for those a missing CTO home must be fatal, never a silent fallback to
    whatever repo the shell happens to be in — that fallback is the 2026-08-13 defect."""
    out, inside, n = [], False, 0
    for l in lines:
        if l == BEGIN:
            inside = True
        elif l == END:
            inside = False
        if not inside and re.match(r"^ROOT=", l):
            if require:
                out.append("CTO_HOME_REQUIRED=1")
            out.extend(ANCHOR_LINES); n += 1
            continue
        out.append(l)
    return out, n


skills_dir = os.path.join(root, ".claude/skills")
for name in sorted(os.listdir(skills_dir)):
    p = os.path.join(skills_dir, name, "SKILL.md")
    if not os.path.isfile(p):
        continue
    text = open(p).read()
    rel = os.path.relpath(p, root)

    heredoc_scan(rel, text)

    if name in EXEMPT:
        continue
    if not re.search(r"\$CTO_REGISTRY|\.cto/projects\.yaml|\$ROOT/scripts/|\$ROOT/docs/personas", text):
        continue

    reads_registry = "$CTO_REGISTRY" in text
    if apply_mode:
        lines = text.split("\n")
        if BEGIN in lines and ANCHOR not in text:
            # Refresh a drifted block in place. Revert-then-reinsert would also work but
            # throws away every hand fix made in the same file since.
            out, i, k = [], 0, 0
            while i < len(lines):
                if lines[i] == BEGIN:
                    while i < len(lines) and lines[i] != END:
                        i += 1
                    i += 1
                    out.extend(ANCHOR_LINES); k += 1
                    continue
                out.append(lines[i]); i += 1
            lines = out
            print(f"refreshed: {rel} ({k} anchor block(s))")
        if BEGIN not in lines:
            lines, n = insert_anchor(lines, reads_registry)
            if n == 0:
                findings.append(f"B  {rel}  needs the CTO-home anchor but has no ROOT= line to replace — add it by hand")
                continue
            print(f"applied: {rel} ({n} anchor site(s))")
        lines = strip_legacy(lines)
        new = "\n".join(lines)
        if new != text:
            open(p, "w").write(new)
            text = new
    elif BEGIN not in text.split("\n"):
        findings.append(f"B  {rel}  missing the canonical CTO-home anchor block (run --apply)")
        continue
    elif ANCHOR not in text:
        findings.append(f"B  {rel}  CTO-home anchor block has DRIFTED from the canonical copy (run --apply)")

    unanchored = [(ln, blk) for ln, blk in bash_blocks(text)
                  if re.search(r"\$CTO_REGISTRY|\$ROOT\b", blk) and BEGIN not in blk.split("\n")]
    if unanchored and apply_mode:
        lines = text.split("\n")
        for ln, blk in reversed(unanchored):        # bottom-up so earlier offsets stay valid
            ins = (["CTO_HOME_REQUIRED=1"] if "$CTO_REGISTRY" in blk else []) + ANCHOR_LINES
            lines[ln - 1:ln - 1] = ins
            print(f"anchored block: {rel}:{ln}")
        open(p, "w").write("\n".join(lines))
        continue
    for ln, blk in unanchored:
        findings.append(
            f"C  {rel}:{ln}  a `!` block uses $ROOT/$CTO_REGISTRY without re-anchoring — "
            f"each block is a separate shell, so the value is empty here."
        )

# ── CHECK D: cwd-anchored SOURCE trees in shell scripts ───────────────────────────────────
# Same class as CHECK B, one layer down. `git rev-parse --show-toplevel` answers "which repo is
# the shell standing in" — a fine anchor for the repo a script OPERATES ON (that is what nearly
# every REPO_ROOT here means, and those are correct). It is the wrong anchor for the tree a
# script COPIES FROM: sync-cto-home.sh resolved TEMPLATE that way, so running it from the CTO
# home — which the fleet-sync instructions require — made TEMPLATE equal TARGET and the script
# refused, blaming the target. Source trees must come from BASH_SOURCE/$0.
COPY_RE = re.compile(r"\b(rsync|cp|install)\b")
for dirpath, _dirs, files in os.walk(os.path.join(root, "scripts")):
    for fn in sorted(files):
        if not fn.endswith(".sh"):
            continue
        sp = os.path.join(dirpath, fn)
        rel = os.path.relpath(sp, root)
        lines = open(sp, errors="replace").read().split("\n")
        cwd_vars = {}
        for i, l in enumerate(lines, 1):
            m = re.match(r"\s*([A-Za-z_][A-Za-z0-9_]*)=.*git rev-parse --show-toplevel", l)
            if not m or "git -C" in l:
                continue
            # `VAR="${VAR:-$(git rev-parse …)}"` is the deliberate SUBJECT-repo idiom: the repo
            # being operated on, with the caller able to override it. That is the correct use
            # of cwd anchoring and the majority of hits here. The bug shape is an unconditional
            # assignment naming the tree the script reads its own assets out of.
            if re.search(r":-\s*\$\(\s*git rev-parse", l):
                continue
            cwd_vars[m.group(1)] = i
        # Only scripts that actually copy things can have a "source tree" to get wrong.
        copies = any(COPY_RE.search(l) for l in lines)
        for var, ln in cwd_vars.items():
            if not copies:
                continue
            for l in lines:
                # Source position = "$VAR/..." appearing BEFORE another path variable on the
                # same line — `sync_one "$TEMPLATE/$d/" "$TARGET/$d/"`, `cp "$SRC/x" "$DST/x"`.
                # Matching only literal rsync/cp lines misses the wrapper-function form, which
                # is exactly how the sync-cto-home.sh bug hid.
                if ("literal-ok" not in l
                        and re.search(r"\$\{?" + var + r"\b[^\"']*/", l)
                        and re.search(r"\$\{?" + var + r"\b.*\$\{?[A-Za-z_][A-Za-z0-9_]*\b", l)):
                    findings.append(
                        f"D  {rel}:{ln}  ${var} is resolved from the CALLER'S CWD "
                        f"(git rev-parse) but used as a copy SOURCE — resolve it from "
                        f"\"$(dirname \"${{BASH_SOURCE[0]}}\")\" instead."
                    )
                    break

# ── CHECK E: positional parameters inside a `!` block ─────────────────────────────────────
# The runtime's substitution regex is `$ARGUMENTS[<digits>]`, `$ARGUMENTS`, or a bare
# `$<digits>` not followed by a word character — applied to the whole document. Only the
# ARGUMENTS forms are a supported way to read invocation arguments; a bare `$<digits>` is
# always either a shell positional or an awk field, and both are silently destroyed.
POSITIONAL = re.compile(r"\$\d+(?!\w)")
for name in sorted(os.listdir(skills_dir)):
    p = os.path.join(skills_dir, name, "SKILL.md")
    if not os.path.isfile(p):
        continue
    rel = os.path.relpath(p, root)
    # WHOLE FILE, not just the `!` blocks: the rewrite has no code-fence awareness, so it also
    # corrupts comments and prose. A "$0" written to mean zero dollars renders as argument text
    # in the doc the CEO reads — same defect, lower stakes, and confusing in exactly the same way.
    for off, line in enumerate(open(p).read().split("\n"), 1):
        if "positional-ok" in line:
            continue
        m = POSITIONAL.search(line)
        if m:
            findings.append(
                f"E  {rel}:{off}  `{m.group(0)}` — the skill runtime replaces every dollar-digit "
                f"token in this FILE with invocation-argument text before the shell, awk, or the "
                f"reader sees it. Use a named variable; read arguments from the ARGUMENTS placeholder."
            )

# ── CHECK F: a bare MCP server in a settings allow-list (2026-10-19) ──────────────────────
# Since Claude Code 2.1.299 an MCP allow rule matches only the exact name it gives: a bare
# "mcp__<server>" no longer covers that server's tools, so it grants nothing while looking like it
# grants everything. List each tool as mcp__<server>__<tool>.
import json as _json
for sf in (".claude/settings.permissive.json", ".claude/settings.devteam.json.template",
           ".claude/settings.cto.json.template", ".cto/settings-overlay.json.example",
           ".cto/settings-overlay.json"):
    sp = os.path.join(root, sf)
    if not os.path.isfile(sp):
        continue
    try:
        allow = (_json.load(open(sp)).get("permissions") or {}).get("allow") or []
    except Exception:
        continue
    for rule in allow:
        if isinstance(rule, str) and rule.startswith("mcp__") and rule.count("__") == 1:
            findings.append(f"F  {sf}  `{rule}` — a bare MCP server rule covers none of its tools "
                            f"(Claude Code >= 2.1.299). List each tool: {rule}__<tool>.")

# ── CHECK G: a human told to run a command as a sign-off (CEO ruling 2026-10-30) ───────────
# The CEO approves in the CTO conversation; the CTO records the words (record-approval.sh). Any
# skill, script, persona or contract sentence that names the CEO/a human, a terminal/shell/command,
# a run/type/hand verb and an approval word, with no negation, is a gate that routes the human to
# a script. Sentence-level, across line breaks. Tests and this file are exempt; `lint-ok` opts out.
ACTOR = re.compile(r"\b(CEO|human|operator)s?\b", re.I)
PLACE = re.compile(r"\bin (a |another |their own |your own |the )?(real )?(Terminal|terminal|shell)\b|another shell|/dev/tty|"
                   r"\b(this|that|the|one|exact) command\b|\bretype", re.I)
DO = re.compile(r"\b(run|runs|running|type|types|typing|retype|paste|execute|records? their|give|hand)\b", re.I)
APPROVAL = re.compile(r"authori[sz]|authority|sign[- ]?off|approv|ratif|\bseal|GRANTED", re.I)
NEG = re.compile(r"\b(never|not|no|nothing|don't|doesn't|without|instead of)\b|\bnor\b", re.I)
files_g = []
for base_g, exts in ((".claude/skills", (".md",)), ("scripts", (".sh", ".py")), ("docs/personas", (".md",)), (".claude/hooks", (".sh",))):
    for dp, _, fs in os.walk(os.path.join(root, base_g)):
        files_g += [os.path.join(dp, f) for f in fs if f.endswith(exts)]
files_g += [os.path.join(root, f) for f in ("CLAUDE.md", "CLAUDE.devteam.md") if os.path.isfile(os.path.join(root, f))]
for pg in sorted(files_g):
    bg = os.path.basename(pg)
    if bg == "lint-skills.sh" or bg.startswith("test-"):
        continue
    text = open(pg, errors="replace").read()
    # sentences, across line breaks; strip comment/echo/quote decoration so script text reads as prose
    pos = 0
    for sent in re.split(r"(?<=[.;!?])\s+|\n\s*\n", text):
        start = text.find(sent, pos); pos = max(pos, start)
        sg = re.sub(r"\s+", " ", re.sub(r"^\s*(#|echo|printf|>)\s*", "", sent, flags=re.M))
        if "lint-ok" in sent or not (ACTOR.search(sg) and PLACE.search(sg) and DO.search(sg) and APPROVAL.search(sg)) or NEG.search(sg):
            continue
        findings.append(f"G  {os.path.relpath(pg, root)}:{text.count(chr(10), 0, start) + 1}  tells a human to run a command as a sign-off: "
                        f"\"{sg.strip()[:100]}\". The CTO records the CEO's words instead (record-approval.sh).")

# ── CHECK H: permissions posture in the settings templates (CEO 2026-11-01) ─────────────────
# The conversation is the gate; the harness is lenient. Every settings template carries the blanket
# Bash allow (routine work runs silently; the docs: Bash(*) is equivalent to Bash) and an ask list of
# the never-uninvited set. deny > ask > allow in every scope, so a rule in both lists is a dead allow.
NEVER_UNINVITED = ("Bash(git push --force*)", "Bash(launchctl load *)",
                   "Bash(gh repo create *)", "Bash(gh repo delete *)", "Edit(.claude/settings.json)")
for sf in (".claude/settings.permissive.json", ".claude/settings.devteam.json.template", ".claude/settings.cto.json.template"):
    sp = os.path.join(root, sf)
    if not os.path.isfile(sp):
        continue
    try:
        perms = _json.load(open(sp)).get("permissions") or {}   # _comment keys are valid JSON; ignore them
    except Exception as ex:
        findings.append(f"H  {sf}  not valid JSON: {ex}")
        continue
    allow, ask = perms.get("allow") or [], perms.get("ask") or []
    if not any(r in ("Bash", "Bash(*)") for r in allow):
        findings.append(f"H  {sf}  no blanket Bash allow — routine work would prompt on every call")
    for r in NEVER_UNINVITED:
        if r not in ask:
            findings.append(f"H  {sf}  ask list lacks `{r}` — the never-uninvited set is the harness's only guard")
    for r in ask:
        if r in allow:
            findings.append(f"H  {sf}  `{r}` is in both ask and allow — ask wins, the allow entry is dead")

# ── CHECK J: a path rule Claude Code never matches (fleet report 2026-11-19) ───────────────────
# File-writing tools (Write, Edit, NotebookEdit) are checked against Edit(<path>) rules only; Glob
# against Read(<path>). Write(...), NotebookEdit(...) and Glob(...) rules are silent no-ops in allow,
# ask or deny — a deny written that way looks like protection and gives none.
_UM = re.compile(r"^(Write|NotebookEdit|Glob)\((.*)\)$")
for sf in (".claude/settings.permissive.json", ".claude/settings.devteam.json.template",
           ".claude/settings.cto.json.template", ".claude/settings.json", ".cto/settings-overlay.json.example",
           ".cto/settings-overlay.json", ".cto/project/settings-overlay.json",
           "docs/project-layer/_templates/settings-overlay.json.example"):
    sp = os.path.join(root, sf)
    if not os.path.isfile(sp):
        continue
    try:
        perms = _json.load(open(sp)).get("permissions") or {}   # _retired_ask is a list of retired rules, not checked
    except Exception:
        continue
    for k in ("allow", "ask", "deny"):
        for r in perms.get(k) or []:
            m = _UM.match(r) if isinstance(r, str) else None
            if m:
                fix = ("Read(%s)" if m.group(1) == "Glob" else "Edit(%s)") % m.group(2)
                findings.append(f"J  {sf}  {k} `{r}` never matches — Claude Code checks this tool against {fix.split('(')[0]}(<path>) rules. Use `{fix}`.")

# ── CHECK I: a `cd …&&` chain that writes git state (fleet report 2026-11-04) ─────────────────
# A chained `cd` that runs in the wrong checkout pushed a stray base branch to another repo. Every
# git write in a recipe names its repository: `git -C <absolute-path> commit|push|update-ref …`.
CDGIT = re.compile(r"\bcd\s+[^\n;|&]+&&[^\n]*?\bgit\s+(?!-C\b)(commit|push|update-ref|tag|branch\s+-[dD])\b")
files_i = []
for base_i, exts_i in ((".claude/skills", (".md",)), ("scripts/cto", (".sh",)), ("docs/personas", (".md",))):
    for dp, _, fs in os.walk(os.path.join(root, base_i)):
        files_i += [os.path.join(dp, f) for f in fs if f.endswith(exts_i)]
files_i += [os.path.join(root, f) for f in ("CLAUDE.md", "CLAUDE.devteam.md") if os.path.isfile(os.path.join(root, f))]
for pi in sorted(files_i):
    bi = os.path.basename(pi)
    if bi == "lint-skills.sh" or bi.startswith("test-"):
        continue
    for n, line in enumerate(open(pi, errors="replace"), 1):
        if "lint-ok" in line:
            continue
        mi = CDGIT.search(line)
        if mi:
            findings.append(f"I  {os.path.relpath(pi, root)}:{n}  `cd … && git {mi.group(1)}` — a chained cd that lands in the wrong checkout "
                            f"writes the wrong repo. Use `git -C <absolute-path> {mi.group(1)} …`.")

if findings:
    print(f"lint-skills: {len(findings)} finding(s)\n")
    for f in sorted(findings):
        print("  " + f)
    sys.exit(1)
print("lint-skills: clean — no quoted-heredoc interpolation, no anchor drift, no unanchored blocks.")
PYEOF
