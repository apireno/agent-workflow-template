# Changelog — agent-workflow-template

Mechanism changes only. This repo is the single lane for workflow mechanism: fleet CTOs report
gaps (`docs/memos/`), the template team implements and syncs. See `docs/personas/cto.md`,
"Mechanism Is Not Yours to Edit".

Newest first.

## 2026-11-19 — Sync keeps home edits; free-disk preflight; lane-watch sees selection menus

Fleet report: the 85cc47c sync silently reverted two home-local controls. Both are upstreamed, and
the sync no longer overwrites a home edit.

- `sync-cto-home.sh` records the sha256 of each mechanism file it writes in
  `<home>/.cto/template-sync.manifest`. A file that differs from both the record and the incoming
  template was edited in the home: it is kept and listed `HOME-EDITED` until it is upstreamed
  (`--overwrite-local` takes the template's copy). Paths in `<home>/.cto/project/home-owned.txt` are
  never written. The first sync after this change only records; protection starts from the next.
  `test-sync-cto-home.sh`: 8 cases.
- `preflight.sh`: free disk on the home volume — warning below `PREFLIGHT_DISK_WARN_GB` (50),
  critical below `PREFLIGHT_DISK_CRIT_GB` (20). What to delete first is a project standing order.
- `lane-watch.sh`: a selection menu (`Enter to select · ↑/↓ to navigate`, `Esc to cancel`) counts as
  a DIALOG, like a permission prompt.

## 2026-11-19 — Permission rules that never match (fleet report: `Write(<path>)` ask rules)

Claude Code checks Write, Edit and NotebookEdit against `Edit(<path>)` rules only, and Glob against
`Read(<path>)`. The template shipped `Write(.claude/settings.json)`-style ask rules in four settings
files; each printed "never matches · use Edit(...)" at every session start (the `Edit(<path>)` rule
beside it was always the real guard).

- Removed from `settings.cto.json.template`, `settings.devteam.json.template`,
  `settings.permissive.json` and the template's own `settings.json`; listed in
  `permissions._retired_ask`, so `settings-posture.sh --check` names them in any home still carrying
  them and `--apply` removes them.
- `settings-posture.sh` also names every `Write(...)` / `NotebookEdit(...)` / `Glob(...)` path rule in
  allow, ask or deny, and `--apply` rewrites it to `Edit(...)` / `Read(...)` — a deny written the
  wrong way looked like protection and gave none.
- `push-to-repos.sh` applies the same rewrite to each lane's generated settings (template + project
  overlay), so one sync clears every dev repo.
- Lint CHECK J refuses those forms in the shipped settings files and settings overlays.
- `test-settings-posture.sh`: 20 cases.

## 2026-11-04 — Project layer; the twelve gate-0 asks (CEO: isolate project items, standing orders)

**Project layer.** `<cto-home>/.cto/project/` and `<repo>/.claude/project/` hold a project's and a
repo's standing orders, checklists (kickoff · handoff · landing · accept) and executable checks;
sync and push never write them. `scripts/agentic/project-layer.sh` runs them: preflight prints the
orders every session and flags a missing/empty layer; lanes get them from the new
`inject-project-layer.sh` SessionStart hook and in every brief; landing and accept run the checks;
the accept decision answers every checklist item. Skeleton: `docs/project-layer/_templates/`;
`/new-project` and `/setup` seed it; the settings overlay moves to `.cto/project/` (old path read).

**Gate.** `derived-artifact-gate.sh --bytes` (rebuild, compare, restore — BYTE-DRIFT); NO-GENERATOR
and BAD-ENTRY refuse in every mode; `seam_probes:` → BLIND. **Landing.** `land-lane.sh` step
`current` (gate --head --bytes + project landing checks) and a `ci-lint.sh` warning; new
`merge-when-green.sh` (PR path: CURRENT before checks, NO RUN distinct from RED, method printed, a
clean lane checkout moved off the landed branch). **Branches.** `branch-census.sh` (squash-merge
aware via merge-tree; protected = checked out / pinned / kept; `--reap`, `--archive-stale`, live
cap); `/handoff` skips a repo over its cap; pre-commit refuses commits on a landed branch; pre-push
refuses creating a foreign base branch; lint CHECK I (`cd … && git push`). **Fleet watch.**
`ci-watch.sh`, `ci-lint.sh` + `docs/ci/_templates/heavy-job.yml`, `lane-watch.sh`,
`cto-heartbeat.sh` + `docs/ops/_templates/com.cto.heartbeat.plist`, `fleet-repos.sh`, `log-line.sh`;
`qa-send.sh` waits for an idle keyboard (exit 8 NOT SENT). **Sprint docs.** plan `**Declares:**`
line + `## LLM-Stage Budget`; dev-report `## Wiring` + `## Statistical Risks`, enforced by
`check-dev-report.sh` at accept; `/sprint-verify`: zero graded items is UNVERIFIED. Tests: project
layer 17, branch census 13, merge-when-green 11, fleet watch 16, gate 47, landing 31. Migration
guide: `docs/memos/20261104-project-layer-migration.md`.

## 2026-11-01 — PR #1 landed (fleet CTO): escalate-to-cto file-drop default, Phase-3 = CTO gate, in-main rule

Reviewed and squash-merged (658ae51). escalate-to-cto.sh drops an inbox memo by default (no model
call), resolves any sprint slug, keeps `claude -p` only behind `--sync`; deny-self-commit hook
message; CLAUDE.devteam.md Step 11/12 + PROTOCOL + templates: lanes no longer self-run Phase-3
reviews (the CTO's independent gate, run at accept); dev-team runbook (uv private-sibling root
cause); one sprint branch in the MAIN checkout, no worktrees (CEO 2026-10-28). Template-team
follow-up in the same landing: `--sync` is now unreachable without `REVIEW_ALLOW_METERED=1`
(usage error, exit 2), the same quarantine every other metered path has; 17/17 tests.

## 2026-11-01 — ask list: `git branch -D` retired; templates can retire ask rules (`_retired_ask`)

First live landing under the posture prompted once — not for the merge, for the LOCAL `git branch -D`
every squash-merge cleanup (and land-lane.sh) does. Local, reflog-recoverable, routine: removed from
all three templates. New: `permissions._retired_ask` in `settings.cto.json.template`; `settings-
posture.sh --check` names a retired rule still present in a home's ask list and `--apply` removes it
(sync never deletes on its own). Remote branch deletion (`git push --delete`) stays on the list.

## 2026-11-01 — Permissions posture: the conversation is the gate, the harness is lenient (CEO ruling)

A project CTO reported auto-mode classifier blocks with no prompt, a "no-op `Bash(*)`" and paste-me
fallbacks. Docs check (Claude Code 2.1.316): `Bash(*)` is equivalent to `Bash`; auto mode DROPS the
blanket allow on entry and a classifier block is not a prompt; `ask` beats `allow` in every scope, so
"don't ask again" can never silence an ask rule. CEO ruling: approve an intent once in the conversation
("yes, merge all the open PRs"), no per-command prompts. Shipped: blanket `Bash` + a never-uninvited
`ask` list (force-push, remote branch delete, launchd, GitHub repo create/delete, permission-file
edits; lanes add `gh pr merge`) in all three settings templates; `scripts/cto/settings-posture.sh
--check|--apply` (apply is a merge that keeps MCP servers, dirs, hooks); preflight reports the hook
input's `permission_mode` and warns in auto; lint CHECK H; `cto.md` "Permissions posture"; CLAUDE.md
Steps 1–2 corrected (bypass is not in the Shift+Tab cycle; `$CLAUDE_PROJECT_DIR` in permission rules
is undocumented); `scripts/cto/test-settings-posture.sh`. Memos: `docs/memos/20261101-permissions-
posture-ruling.md` answering `20261101-permissions-step-remote-approval.md`.

## 2026-10-30 — record-approval.sh records the most recent matching CEO message (fleet report)

In a long CTO session "ok approved" matched a 2026-09-29 message before the CEO's 2026-10-30 one,
so the record carried the wrong date and message id. The recorder now takes the MOST RECENT CEO
message containing the words, says when more than one matched, and `--message <uuid>` pins a
specific one (refused if that message lacks the words). `check-authorization.sh` verifies the
recorded `message:` itself, not any message with the same words. Tests: approval-record 21 (+6, two
matching messages on different days).

## 2026-10-30 — the CEO approves in the conversation; the CTO records the words (CEO ruling)

**Ruling (CEO, 2026-10-30):** the CEO approves in a conversation with the CTO and never runs a
script in another shell to approve anything ("you run the command not me"; "the proper behavior is
for me to approve in a session like this not run a script in another shell").

**RCA.** The 2026-10-19 "CEO-only gate path" (`ceo-authorize.sh`: a terminal, a retyped gate name,
a sha256 seal) was built by this template from an agent's memo after a safety classifier refused a
CTO session's write. It was never checked against a CEO ruling, the CEO never adopted or ran it,
and the only real precedent was already the CEO's chat words recorded by the CTO. Synced
fleet-wide, it led a lane to invent an `authorization_gate:` and a CTO to send the CEO to a
Terminal three times. The "forged signature" framing was wrong for CTO-recorded approvals.

- **Removed** `scripts/agentic/ceo-authorize.sh` and its test. New
  `scripts/cto/retired-mechanism.txt`: `sync-cto-home.sh` and `push-to-repos.sh` now delete the paths
  the template removed (their copies never deleted, so retired scripts lived on downstream).
- **New** `scripts/agentic/record-approval.sh <sprint-dir> <gate> --words "…" --scope "…"`: the CTO
  records the CEO's words verbatim with scope, date (of the CEO's message), `recorded_by: CTO`, the
  session id and message uuid. It refuses outside a CTO-home session and refuses words that are not
  in a message the CEO typed in this session (a paraphrase, the assistant's own text, a tool result).
- **Reworked** `check-authorization.sh <sprint-dir> <gate>` (same CLI and exit codes, so callers keep
  working; `--token` removed): validates the fields, refuses `recorded_by` other than CTO, and when
  the session transcript is on this machine refuses a non-CTO-home session or unsaid words; an entry
  whose transcript is elsewhere is judged on its fields and says so. Never prints a command for the
  CEO. Shared logic: `scripts/agentic/_approval_transcript.py`.
- **Docs:** `docs/personas/cto.md` "CEO approvals — recorded from the conversation"; `CLAUDE.md`
  section on stating provenance and on a classifier refusal (tell the CEO, ask again, never route to a
  script); `CLAUDE.devteam.md`: lanes neither record approvals nor create human gates — a gate needs a
  CEO ruling cited in its definition.
- **Lint CHECK G** (`lint-skills.sh`): fails any skill, script, persona or contract sentence that
  tells a human to run a command as a sign-off.
- Tests: `test-approval-record.sh` (15).

## 2026-10-28 — review engines can no longer become unkillable orphans (fleet RCA)

`agy` review processes lived for days, ignored `kill`, and were re-parented to launchd. Three causes
compounded: `--print-timeout` bounds only agy's print phase; nothing outside it had a clock; and
`vp-review-detach.sh` runs the review subtree with TERM/HUP/INT ignored (required — it must outlive the
skill shell), which agy inherited and a non-interactive bash cannot undo.

- **`agy-exec.sh`** runs agy under a perl supervisor (macOS has no `timeout`): default TERM/HUP/INT
  restored for agy, its OWN process group, a hard wall clock (`AGY_TIMEOUT` + `AGY_HARD_GRACE`,
  default +60 s) that kills the whole group (TERM, then KILL after 5 s) → exit 124 "HARD-TIMEOUT".
  The supervisor also takes the group down if it is itself TERMed, so killing it never orphans agy.
  Records the group in `$AGY_PIDFILE`.
- **`vp-review-detach.sh`** keeps the signal immunity and sets `AGY_PIDFILE=<out>/<vp>.agy.pid`.
- **`vp-review-wait.sh`** reaps on give-up (default; `--no-reap`): a row still running past
  `VP_REVIEW_REAP_AFTER` (default timeout + grace + 120 = 780 s), or a failed row whose engine is still
  alive, gets its group and wrapper SIGKILLed and reads `failed: hard-timeout (reaped)`.
- **Preflight §10**: host-wide warning for any `agy … -p` older than 2 h, with the `kill -9` line.
- `test-agy-hard-timeout.sh`: 13 assertions with a TERM-ignoring fake engine (hard clock under
  inherited SIG_IGN; supervisor killed mid-run; through the detach with its launcher gone; reap).

## 2026-10-19 — landing pushes; CI warns until a repo's first green landing (CEO ruling)

The fleet asked whether to keep landing locally with rare pushes. CEO: push on landing — the audit's
first finding was work that existed only on one laptop. `land-lane.sh` already pushed; added the
rollout so it is livable: `.claude/land.yaml` `ci: auto|strict|advisory` (default `auto` = red CI
WARNS and lands until this repo's CI has passed once on a landing — recorded in
`.claude/ci-green-seen` — then red is REFUSED). `.claude/land.yaml.example` also documents
`archive:`. Test: land-lane 23 (adds the auto warn → green → refuse sequence and `advisory`).

## 2026-10-19 — Sprint A field-test fixes (fleet report)

- **reap-worktrees: "merged" also counts the LOCAL base.** A fleet that lands locally and pushes rarely
  has origins that lag; judging only against `origin/<base>` kept every locally-merged worktree alive
  forever. Rows now say `merged` (on origin) or `merged-local` (in local base, not pushed — reapable,
  with "push <base> soon"). The WORKTREE column no longer truncates long paths. Test: 11.
- **deny-authorization-forge matches what a command DOES, not what it mentions.** It blocked a memo
  heredoc that named the recorder. Now shlex-tokenized: the recorder blocks only at a command position
  (incl. behind bash/env/nohup/script), heredoc bodies are commands only when fed to a shell, and a
  data heredoc blocks only for real write code. `test-authorization-forge-guard.sh`: 17 cases.
- **/close-window no longer leaves CRASHED.** It writes `.claude/CLOSING` before killing the session;
  `session-end-record.sh` treats a fresh note as a deliberate close.
- ADR-003 / changelog corrected: the worktree-hooks gap applies only where `.claude/` is untracked.

## 2026-10-19 — repo hygiene in the mechanism: /sprint-accept lands the sprint (ADR-003, Sprint A)

A fleet audit: ~2 months of unpushed work, 103 abandoned worktrees (74 GB), 300+ merged branches,
a feature branch acting as main, CI red unnoticed; then live worktrees deleted by hand, twice.

- **`land-lane.sh`** (called by `/sprint-accept`; `--land` re-runs it): scoped commit of the sprint dir →
  refuse a lane missing `origin/<base>` → CI on the lane head (red refused; `--allow-red "<reason>"`
  recorded) → fast-forward push → `sprint/<slug>` tag → delete the lane branch → archive + remove the
  worktree → delete the local branch. `landing: COMPLETE | INCOMPLETE at <step>`; `.claude/landings.log`.
- **`archive-worktree.sh`**: untracked files + allowlisted ignored outputs, secret-shaped files withheld,
  sha256-verified before any removal; a failed archive keeps the worktree.
- **`reap-worktrees.sh`**: report / `--reap`; refuses anything a process, window, live session, pins
  file, data manifest or live lane's sprint dir references. No `--force`.
- **`.claude/githooks/pre-push`**: no direct pushes to base unless `land-lane.sh` made them;
  `ALLOW_BASE_PUSH` is a logged exception. **Installer fix:** `core.hooksPath` is now ABSOLUTE — a
  relative path resolves per worktree, so where `.claude/` is untracked no hook ran in a lane worktree.
  (Corrected 2026-10-19: where `.claude/githooks` is tracked, worktrees had the hooks all along.)
- **`pinned-worktree.sh`** + `.claude/pins.yaml`: idempotent, sparse, refuses a moved pin.
- **Derived artifacts at their pin** (amends ADR-002): `pin_lock`/`pin_key`/`pin_arg`/`external`;
  `--fix` reproduces the pin, `repin` moves it, external-without-pin refused.
- **CHECK F** in `lint-skills.sh`: a bare `mcp__<server>` allow rule (covers no tools since Claude Code
  2.1.299). Removed the bare entries from the settings templates.
- Tests: land-lane 18, archive 10, reap 10, pinned-worktree 7, pins 10.

## 2026-10-19 — review engine: agy with a stamped kimi fallback (CEO ruling); OpenRouter pass-throughs

- **Fallback.** `.review-engine-fallback` (or `REVIEW_ENGINE_FALLBACK`) names a CLI engine that
  `vp-review.sh` tries once when the primary's retries produced nothing (including a primary CLI
  that is not installed). Never silent: a stderr warning; the verdict's first line reads
  "Engine fallback: this review ran on kimi because agy produced none (<reason>)"; a row in
  `<repo>/.claude/engine-fallbacks.log`; preflight §8c counts the last 7 days per repo. A non-CLI
  fallback is ignored; claude-p still needs `REVIEW_ALLOW_METERED=1`. `resolve-review-engine.sh
  --fallback`. `test-review-fallback.sh`: 12 assertions. Amends the 10-12 RCA's "no automatic
  fallback" line.
- **`openrouter-chat.sh`**: opt-in `OPENROUTER_TEMPERATURE`, `OPENROUTER_JSON=1` (JSON mode),
  `OPENROUTER_SYSTEM`; echoed on the usage line. The default request is byte-identical. The header
  now says it is the review executor, not a production client.

## 2026-10-19 — weekend defects from a fleet CTO: authoring engine, human gates, bug ids, ACK watcher

- **`/sprint-fanout` drafts on the AUTHORING engine** — `resolve-review-engine.sh --role author`:
  `AUTHOR_ENGINE` env > `.author-engine` > `subagent`. The review engine (agy/kimi) is for judging, not
  drafting; a fleet on agy had every plan drafted by a chat call that could not see the repo.
  `--sprint` is required for a real run (the old default wrote `sprint-XX-TBD` dirs) and takes a
  slug; a leading `sprint-` is stripped. Zero plans from a CLI engine exits 3 ("FAILED: 0 of N");
  the subagent path no longer prints "Writing plans…" before anything is drafted.
- **Human-only gates get a CEO path that no agent can take.** `ceo-authorize.sh` (the CEO runs it in a
  real terminal; needs /dev/tty; retype-the-gate confirmation; sealed record in
  `CEO-AUTHORIZATION.md`) and `check-authorization.sh` (token line OR a valid sealed record). New
  `deny-authorization-forge.sh` hook (CTO home + dev repos) blocks sessions from writing the record or
  running the recorder. The request had the CTO write the authorization on the CEO's word; that is
  the forged sign-off the classifier refused four times, under a new file name, so it was not built.
- **`next-bug-id.sh`**: one fleet bug sequence in the CTO home, locked, seeded above every id cited in
  any registered repo's docs; 3-digit ids. Bug template and dev-team contract point at it.
- **`wait-for-ack.sh`**: assistant messages only, appended after start, `ACK <TAG>` on its own line —
  the CTO's prompt and a lane's promise in prose never match. Resolves a repo, name, window id or file.
- **`session-for-path.sh`** + `qa-send.sh` fallback: a lane launched in the main checkout that moved
  into a worktree recorded its session id there; qa-send now finds the session working in the dir.
- Tests: `test-next-bug-id.sh` (8, incl. 10 parallel calls), `test-ceo-authorization.sh` (9, incl.
  tamper), `test-wait-for-ack.sh` (6).

## 2026-10-19 — a skill's parse error stops it; it never widens it

`/sprint-fanout … --repos a,b --sprint 07` printed "Unknown flag", dropped the repo list, and drafted
plans for all 14 registered repos. Every skill documented `--repos a,b` but parsed only `--repos=a,b`,
and every one warned and carried on. `/handoff` had the same shape — there, 14 Terminal tabs.

- `handoff`, `sprint-fanout`, `vp-review`, `new-project`: value flags take `--x v` or `--x=v`.
- All six flag-taking skills (plus `close-window`, `qa-ux`): an unknown flag, a stray extra word, or
  a flag missing its value exits 2 with the reason. Nothing is guessed.
- `scripts/cto/test-skill-flags.sh`: runs each skill's own parse block in bash and zsh, 24 assertions.
- `model-budget.sh`: a stale calibration now says exactly how to refresh it (`/usage` is interactive;
  no script can read it).

## 2026-10-19 — `agy` picks its model at call time (the pinned one was retired)

`agy` auto-updated to 1.4.2 and Google retired `gemini-3.1-pro-high` (Gemini 4 Argon replaced it).
`agy-exec.sh` had that id hard-coded, so every lane review failed until someone edited the file.
Now the model is resolved from `agy models` on each call (cached an hour): unset `AGY_MODEL` picks
the best Gemini offered (non-Flash, `-high`, newest); `AGY_MODEL=a,b,c` takes the first offered;
nothing offered → exit 2 listing what is. `test-agy-exec.sh`: 20 assertions. Live: auto-selected
`gemini-4-argon-high` on agy 1.4.2.

## 2026-10-12 — `agy` empty completions: root cause and fix (RCA `docs/rca/2026-10-12-agy-empty-completions.md`)

~28% of `agy` reviews since 10-08 came back empty ("jetski: no output produced — a tool required the
"read_file" permission … auto-denied"). Review prompts invite tool use; headless mode auto-denies the
tool and the denial aborts the turn. Prompt-dependent, not size-dependent. `--mode plan` was a silent
no-op beside `--disable-slash-commands` and was never a guard. Reproduced 6/6 on a captured failing
prompt across three configurations; a no-tools preamble fixed it 2/2 there and 6/6 through
`vp-review.sh` on three other failing dev-reports.

- `agy-exec.sh`: no-tools preamble first in every prompt; `--mode plan` dropped; a tool denial exits 3
  as `TOOL-DENIED` naming the tool. `test-agy-exec.sh`: 15 offline assertions.
- `CLAUDE.devteam.md`: what a lane does when its review engine is down — record the gap with the
  exact error, never switch engines, close with `Phase-3 reviews pending: engine <name> down`.

## 2026-10-07 — `agy` review engine (Google Antigravity CLI, Gemini 3.x)

The Gemini CLI engine died for this plan on 2026-06-19; Antigravity's own CLI, `agy`, works. And the
review engine turned out to be most of the fleet's OpenRouter bill: ~$22 of ~$31 in the last 30 days,
547 kimi reviews averaging ~10k output tokens each. `agy` runs on the Antigravity plan's quota.

- `scripts/agentic/agy-exec.sh`: stdin → stdout like the other executors. Verified against agy
  1.3.1: `-p` takes the prompt as its value (no stdin), so it is passed as an argument (refused
  above 900 KB). Runs in an empty scratch dir, `--mode plan`, `--disable-slash-commands` (review
  prompts quote skill names), never auto-approving tools; reports any file the session creates.
  Gemini models only (default `gemini-3.1-pro-high`, `AGY_MODEL` overrides) — agy also offers
  Claude, and a "cross-family" review on Claude is not one. Empty output = failure (exit 3).
- Wired everywhere `codex` is: resolver, `set-review-engine.sh` menu, `vp-review.sh`,
  `ideo-sprint.sh`, `ideo-cross-repo.sh`, `request-merge.sh`, `vp-author.sh`, `/vp-review`,
  `/sprint-fanout`.
- Live run: a VP-Eng review of a 39 KB prompt in 35 s, 4.6 KB structured verdict, repo untouched.

## 2026-10-03 — the last unguarded `claude -p` paths: IDEO Phase 5 re-routed, call-dev-team quarantined

A field CTO's report. `scripts/cto/ideo-cross-repo.sh` ran its Phase 5 cross-repo synthesis by
piping the aggregate prompt into `claude -p` — the metered Agent SDK pool — while the per-repo
phases already resolved their engine. Preflight had flagged it since June.

- **IDEO Phase 5 resolves through `resolve-review-engine.sh`** against the CTO home, up front,
  before phases 1–4 spend anything. kimi → `openrouter-chat.sh`; gemini/codex → their CLIs;
  `claude-p` only with `REVIEW_ALLOW_METERED=1` (the resolver's standard refusal otherwise);
  `subagent`/`handoff` write the prompt, skip the call, and print
  `SYNTHESIS=deferred-to-orchestrator prompt=… out=…` for the CTO session. An empty or failed
  engine answer is a failure (exit 3), never a synthesis file. `--engine` overrides per run.
  `CLAUDE_BIN` is gone.
- **Phase 6 routes only from a real synthesis**; otherwise it says it skipped.
- **`call-dev-team.sh` is quarantined, not re-routed.** It runs a whole dev-team sprint as a
  tool-using agent, which no chat engine can, and `/handoff` superseded it. It refuses without
  `REVIEW_ALLOW_METERED=1` and points at `/handoff`; `orchestrate-sprint.sh` inherits the gate.
- `scripts/cto/test-ideo-cross-repo.sh`: 22 assertions, stubbed phases and stubbed `claude`;
  14 of its checks failed against the pre-fix script. The preflight warning is gone.

## 2026-09-25 — model policy: lane model by default, stretch model by approval, weekly budget read

A field CTO's request after the stretch model's weekly allowance ran out a day before the
reset. Measured from the transcripts: 92% of the stretch model's weighted tokens went to the
CTO session, and 265 of its 374 tool turns on it that week were pure shepherding (poll, sleep,
send, peek, commit, log). Ten subagents inherited it from the parent. Six lane sessions came up
on it — none through `/handoff`, whose pinned tabs all started on the lane model; every one was
opened by hand, and a hand-typed `claude` takes whatever `/model` last saved.

- **Policy** (`docs/personas/cto.md` "Model Policy", CTO contract Step 5b, `CLAUDE.devteam.md`):
  lane family everywhere by default; the stretch family only for evidence-judgment work, on the
  CTO's recommendation and the CEO's switch. Families are named once, in `.cto/model-budget.yaml`.
- **`MODEL ADVICE` line** at session start and at every change in the kind of work. Advisory;
  the CTO never switches the model. Lanes flag `## Next step is a design decision` instead of
  escalating themselves.
- **`scripts/cto/model-budget.sh`** (preflight §8b): tokens per model per repo since the weekly
  reset, CTO share, last-24h rate, runway against a `/usage` calibration (allowances are not
  published in tokens, so the CEO records a percent at a time and the script derives the rest).
  Warns RUNWAY, LANE-ON-STRETCH (naming `/handoff` vs hand-opened), SUB-ON-STRETCH,
  ROUTINE-ON-STRETCH (heuristic over the tool mix). 16-assertion fixture test.
- **Pinning**: `/handoff` refuses a lane pinned to the stretch family unless the CEO passes
  `--model=` on that invocation (a stale file line or a leftover env var is not approval).
  `/vp-review` and `/sprint-fanout` print `AGENT_MODEL=` and every Agent call passes `model:`;
  `resolve-devteam-model.sh` gains `--alias` and `--is-stretch`. The routing table's "inherit"
  rows are gone.

## 2026-09-06 — governed derived artifacts: regenerate-on-change hygiene (ADR-002)

A field CTO's request, on the CEO's mandate: repos whose code graphs are generated from the
AST must keep them regenerated at every change, enforced where the fleet actually lands code.
The RCA behind it: a data-flow graph 3.5 weeks and ~100 commits stale; the only gate was a
pull-request CI workflow in a fleet that commits directly; the graph's roots pointed at a
retired engine; no persona, brief, or skill carried the obligation. Two June promissory notes
(ADR-001's `reindex` contract, the VP-Eng "UML derived from the AST" clause) had no mechanism.

The unit is not "the code graph" but any **derived artifact** — the staleness direction of the
declaration `.claude/generated-paths` already makes for hand-edits. Directional, not
prescriptive: the template ships mechanism, guideline and reminders; rigor (`mode: block|warn`,
`warn_until`, boundary typing, join strictness) is a per-repo knob the project CTO sets.

- **`.claude/derived-artifacts.yaml`** (see `.example`): artifacts + generators, never files.
- **`scripts/agentic/derived-artifact-gate.sh`**: stamp-based, never reads the artifact. Four
  checks — STALE, LEAK (a seam outside the closure: the dark-mechanism detector), DEAD-ROOT
  (the retired-engine case), NO-GENERATOR (never a silent pass). `--fix` rebuilds + stamps +
  scoped-stages. 35-assertion fixture test.
- **Enforced where the lane can still act, in order:** `/handoff` brief standing-deliverable
  block → `derived-artifact-reminder.sh` Stop hook (once per new finding, never a loop) →
  `/sprint-verify` standing rows → `.claude/githooks/pre-commit` backstop via local
  `core.hooksPath` (chains an existing hook) → the same script in CI → `preflight.sh` §9 at
  CTO session start for every `derived_artifacts: required` registry entry.
- **Cross-repo boundaries** (§7): each graph stops at its edge; `scripts/cto/join-ledger.sh`
  joins consumer-driven (needs ⊆ emits) into `.cto/join-ledger.md`; a mismatch never blocks a
  commit — the CTO rules which side moves.
- Text: `CLAUDE.devteam.md`, VP-Eng §6b item 8 (third automatic BLOCKER: stale derived
  artifact) and §8, dev-team §9, CTO session-start step 5, sprint-plan DoD, dev-report row.

## 2026-09-03 — `default` is a devteam-model value, and now the built-in

A field CTO wanting the fleet to follow Anthropic's default as it moves set
`.cto/devteam-model` to `inherit`. Expected behaviour for the value; wrong value for the
intent; and the gap was in what we offered. `inherit` means *whatever /model last saved
globally* — equal to the account default only until someone runs /model, at which point it
re-opens the RCA below.

The menu had `opus` (an alias: tracks a family, not Anthropic's choice, and does not select
the 1M build) and `inherit` (tracks /model). Neither says "the account default, isolated
from /model" — which is what people actually mean.

`default` says it, and the CLI takes it: `claude --model default` draws no catalog warning
where `claude --model bogus-model-xyz` draws `"bogus-model-xyz" isn't described by this
version's model catalog`. It reads the ACCOUNT default rather than the saved one — a
`/model default` on 2026-07-26 resolved to claude-opus-4-8[1m] while the saved default was
Sonnet 5 — and being a CLI flag, /model cannot move it. Now first-class and the built-in,
replacing `opus`. It also settles the alias-vs-full-name tension from the entry below: the
account default carries its context variant, so you get the 1M build without pinning a name
that ages.

Limitation surfaced rather than hidden: `default` and `inherit` resolve at LAUNCH, so the
drift checker cannot know the expected family statically. It assumes `opus` and prints that
it is assuming; `CTO_EXPECTED_MODEL` overrides when the account default moves families.

## 2026-09-03 — orchestrated windows pin their model; the CTO's picker stops reaching them

Follow-on to the entry below, from the CEO's actual requirement: the CTO window's model
is a per-task choice made freely, an orchestrated tab's model is fleet policy that must not
move when that choice is made. One machine-global default cannot serve both, so the
launchers stop using it.

`claude --model X` is scoped to the session it launches ("Model for the current session",
per its own --help) and writes nothing back to the saved default. So pinning at launch
does not disturb the picker, and the picker no longer reaches the tab.

New `scripts/cto/resolve-devteam-model.sh`, same shape as `resolve-review-engine.sh`:
`DEVTEAM_MODEL` env > `.cto/devteam-model` (fleet default + optional `<repo>=<model>`
overrides) > built-in `opus`. `inherit` restores the old behaviour deliberately and on the
record. `/handoff` passes the resolved pin per repo and takes `--model=<x>` for a one-off;
`/resume-dev-team` resolves identically, so a crash recovery cannot quietly return a repo
to the global default mid-sprint; `qa-drive-claude.sh` likewise.

The built-in default is an ALIAS, not a full model name — an alias tracks the latest model
of its family, where a pinned full name ages into a retired one with nobody editing the
line. Full names are for variants an alias does not select (the 1M-context build).

`check-fleet-model.sh --audit` changed meaning with it: pinning is now correct, so it fails
on a *hardcoded* model at a launch site rather than on the presence of a pin. Proven both
directions — a planted `--model claude-fable-5-1` exits 3, removing it exits 0. The
post-launch check compares against the resolved pin, so a flag that failed to apply is
caught instead of reading as success.

Windows the CEO opens by hand still inherit the global default. The pin reaches
launcher-spawned tabs only, which is the whole point.

## 2026-09-03 — dev tabs inherited a Fable default nobody set here

Reported from the field: several `/handoff` windows ran on Fable rather than the Opus default,
and the CTO agent had not instructed a model change. It hadn't, and neither had any script.

`/model` does two things under one keystroke: it changes the window you typed it in, **and** it
writes the choice as the machine-global default for every session started afterwards. A
selection made in the CTO-home window at 2026-09-02T01:43:54Z was inherited twenty minutes
later by all three tabs of a `/handoff` fan-out — proven at message #1 of each transcript, so
nothing switched mid-session; each tab was born on Fable. A fourth handoff four hours later did
the same. The picker's own wording has changed under us: transcripts from v2.1.145 record "for
this session", v2.1.156 onward record "and saved as your default for new sessions". The habit
outlived the semantics.

Nothing in this repo pins a model — no `--model`, no `ANTHROPIC_MODEL`, no `"model"` key in any
shipped settings file — and that is correct behaviour, not the bug. The bug is that the value
deciding the cost of every orchestrated session is held in state this repo cannot see, and a
tab on the wrong model still produces perfectly good work. Nothing fails; the quota reports it
days later without naming the sprint that spent it.

Fix is observation, not pinning — pinning would trade a silent wrong model for a silent stale
one. New `scripts/cto/check-fleet-model.sh`: `--audit` asserts no launch site pins a model
(the standing answer to "are the handoff scripts setting it?"), default mode reads the model
each session **actually ran on** out of its own JSONL and exits 3 on drift, because
configuration does not hold that answer and the transcript does. Wired into `preflight.sh` for
CTO homes only, and into `/handoff` as a post-launch check that prints the model each tab
started on before the CTO reports the handoff as done.

Operator note carried in both: a running session keeps the model it started on, so correcting
the global default does not move a live tab.

RCA: `docs/memos/2026-09-03-rca-handoff-model-inheritance.md`.

## 2026-09-01 — the CTO-home anchor never worked (skill argument rewriting)

Reported from the field: `/handoff` failing "no CTO home found" regardless of cwd and
regardless of the `~/.cto/home` anchor the error message recommends. The report was right on
root cause and evidence, and understated the impact.

The skill runtime rewrites argument placeholders in SKILL.md before the shell runs, and its
regex matches any dollar-digit token. Measured against a probe skill: it is document-wide with
no code-fence awareness (comments and prose included), there is no escape (a backslash renders
it **empty**), it beats the shell (a function's own positional is replaced before bash sees it,
so the caller's real argument is discarded), and with no arguments it substitutes nothing.

That last property is why this is not "broken when passed arguments" but **never worked**. The
anchor's first test renders as `[ -n "" ]`, so it fails for every candidate on every path —
env vars, the upward walk, the `~/.cto/home` fallback. Executed while standing in the CTO home,
the case that cannot fail, it still printed "no CTO home found". So for six weeks `/handoff`
was hard-down and the other eleven anchor-carrying skills fell back to the cwd repo 100% of the
time, saved only by the CEO usually standing in the right place. The block exists to stop
relying on exactly that luck. `dirname: illegal option -- -` was the same bug waving, read as
cosmetic noise for two weeks.

Introduced here, in `ed27f56`, by the fix for the *previous* anchoring defect. The block written
to replace a confident wrong answer about which repo we are in shipped as a confident wrong
answer about which repo we are in.

Fixed: no positional parameters in the anchor at all (named variables; brace-wrapped positionals
survive the rewrite and are deliberately not used, because the next person to write the bare form
reintroduces a silent bug). Lint **CHECK E** flags any dollar-digit token anywhere in a SKILL.md,
whole-document to match the runtime's own scope. That found four more offenders the report did not
reach: `awk '{print $6}'` in `digest` (awk field references are the same token class), functions
taking positionals in `lane-check` and `vp-review`, and `$0` written in prose meaning *zero
dollars*, rendered to the reader as argument text. Also `dirname --`, and a failure message that
no longer recommends the remedy you have already applied.

Verified by the property that matters: substituting argument text into all 18 SKILL.md files is
now a byte-for-byte no-op. Plus the anchor resolving from a drifted dev repo, CHECK E catching an
injected regression, and a live `/escalate-drain` with the exact failing argument shape.

The lesson: `/handoff` already carried a comment — written when the anchor was — saying not to use
awk field references *because the harness substitutes them*. Correct diagnosis of this exact
defect, forty lines from where the broken block was pasted in, recorded as a local quirk instead of
a rule about the rendering layer. A finding written down where it was found does not generalise.
CHECK E is that finding written down as a rule.

RCA: `docs/memos/2026-09-01-rca-skill-argument-rewriting.md`.

## 2026-08-27 — composer suggestions are not directives (authorship guards)

A watcher reported *stranded input* in a live dev-team session and, per standing doctrine,
tried to submit it. Twice. The text was Claude Code's own generated grey composer suggestion —
nobody had typed it. Only a busy composer stopped the submit.

Window reads carry no colour. Claude Code renders its generated suggestion through the same
input renderer as typed characters, in the same cells, differing only by a dim attribute that
`Terminal … get contents` strips — and the suggestion is persisted nowhere to compare against.
A suggestion and a human's unsubmitted draft are byte-identical to every watcher here. Because
a suggestion is generated from the session's own context, submitting one hands the session its
own last recommendation back **wearing its principal's authority**: not a fabricated result,
a fabricated authorization.

Root cause was one sentence in a header. `window-peek --input` called what it found "stray
input" and "the operator's draft" — an authorship claim the script had no way to make — and a
downstream doctrine reasonably read that as licence to submit. The mechanism never submitted
anything; the seam did.

Fixed at the source rather than by detection, because detection is impossible here and saying
so is part of the fix: every interactive launch path now exports
`CLAUDE_CODE_ENABLE_PROMPT_SUGGESTION=0` (read by the vendor ahead of any feature gate or
setting), and `promptSuggestionEnabled: false` covers sessions started by hand in a dev repo.
Then the fences, because a session can still attach to a window we did not launch:
`window-peek --input` warns on every hit; `--authorship` proves the switch is set for a window
(0 = provably off, 3 = unknown — never "probably human"); `qa-send` refuses a whitespace-only
payload, whose only effect is to submit whatever is already in the box, unless a named human
attests to having typed it. Doctrine lives where the grant lives — `cto.md`, `CLAUDE.md`,
`scripts/cto/README.md`, `/send`.

The audit turned up a second instance of the same class: `/close-window` answered the macOS
"Terminate" sheet by clicking the button on *every* Terminal window, since System Events
cannot see Terminal's window ids. With two sheets up it could have killed a live sprint while
tidying a finished tab. It now refuses on ambiguity.

`scripts/cto/test-authorship-guards.sh` — 13 assertions. The launch-site scan is written as
"every `do script` that starts claude", so a path added later is covered without anyone
remembering; a negative control reconstructs the pre-fix script and confirms it *would* have
reached the keystroke path.

The durable rule: **a watcher may report what it observed, never who caused it.** Where the
second is needed and cannot be measured, remove the ambiguity at the source or ask a human.
RCA: `docs/memos/2026-08-27-rca-observed-text-is-not-attributed-text.md`.

## 2026-08-14 — duplicate-native-library detection (acme-core BUG-308)

`scripts/agentic/check-native-dupes.sh`, wired into `preflight.sh`. Detects two copies of one
C++ runtime inside a single Python environment — the condition behind an interpreter-teardown
SIGBUS that produced 41 crash dumps on one machine before anyone read one.

The template cannot fix a dev repo's dependency graph, but it can stop the condition recurring
silently. That is the whole contribution: **38 of 41 dumps were one signature**, and nothing in
the workflow was ever going to say so, because the crash happens at `exit()` — after the work
is done and the artifacts are written. It never failed a test. Every instance looked ignorable.

Two detectors: a hazard-list check for duplicate process-global runtimes (`libomp` ×3 here),
and a symbol-level check that catches the case filenames cannot — `_sentencepiece…so` and
`_spp…so` are unrelated names carrying the same vendored library.

Precision mattered more than coverage; the first draft reported 60+ benign vendored copies and
would have been switched off in a week. Nested interpreters are pruned (one package ships an
entire second Python), findings group by owning *package* rather than by file (pyarrow ships
four interlinked libraries — one copy, not four), and only runtimes holding process-global
state are reported. Cached and keyed on an environment fingerprint: ~10s cold, 0.8s warm,
refreshed in the background so a session start never waits for it.

## 2026-08-14 — seven field defects from the acme fleet

From `template-gap-report-20260814` (acme-cto), filed after a real orchestration session.
Every item was worked around session-locally and left unpatched upstream, so all seven were
still live here. Full mapping in `docs/memos/2026-08-14-remediation-seven-defects.md`.

The unifying shape, again: **a failure that reports success.** A skill that dies on every
invocation, an empty file that reads as a clean review, a message that clears the input box
and is never read, a resolver that confidently returns the wrong fleet.

### Fixed

- **`/sprint-status` and `/peek` were dead on every invocation.** A single-quoted heredoc
  (`<<'PYEOF'`) with `open('$CTO_REGISTRY')` inside: no expansion, so python got the literal
  string. `/peek` carried the same bug undiagnosed. Registry paths now pass as `argv`.
- **`/vp-review` killed its own reviews.** The skill body fired reviews and `wait`ed inside a
  ~2-minute shell budget; long kimi reviews were SIGTERMed. New `vp-review-detach.sh` launches
  them immune to the group kill (`trap "" TERM` survives `exec`), `vp-review-wait.sh` polls
  from the main loop where the budget is minutes.
- **Zero-byte verdicts.** `vp-review.sh` redirected the engine straight at `<vp>.md`, which
  creates the file before the first byte — a kill left an empty verdict that read downstream as
  a completed review with nothing to say. The engine now writes to a temp file and the final
  path is created only by an atomic rename, so no abnormal exit can publish an empty one.
- **CTO-home anchoring.** `$CLAUDE_PROJECT_DIR` was empty in skill shells and the git-root
  fallback resolved to whatever repo the shell sat in. One canonical anchor block
  (`scripts/cto/_cto-home-anchor.sh`) in 10 skills tries `$CTO_HOME` → `$CTO_REPO` →
  `$CLAUDE_PROJECT_DIR` → walk-up → `.cto-path` → `~/.cto/home`, **validates** each candidate,
  and fails naming the actual cause. It also rejects the public template's placeholder registry,
  which otherwise resolves cleanly and reports a fleet of repos that do not exist.
- **Focus-guard leaks.** Two incidents typed message fragments into the operator's WhatsApp and
  Chrome mid-injection. `qa-send.sh` now pastes via the clipboard (one event, not seconds of
  keystrokes) and **re-verifies focus between the paste and the Return**, so a steal in between
  aborts before anything can be submitted in the wrong app. Clipboard is saved and restored.
  `--type` restores the old mode.
- **Swallowed sends.** `--verify-submit` treated a cleared input box as delivered; a queued
  ruling was dropped at turn end with the box clear. Verification now has a second stage
  against the session transcript on disk (`--repo` / `--transcript`), and reports
  `PROCESSED` / `DELIVERED` / `SUBMITTED BUT NOT PROCESSED` (exit 6) distinctly. Without a
  transcript it says so rather than claiming delivery.
- **Phase-3 lane.** `CLAUDE.devteam.md` now names the two review files the dev lane owns and
  states that `phase3-review-*`, `cto-decision-*` and `conformance.md` are CTO-lane — with the
  reason (an accept-gate a team commissions for itself is not independent of it).
- **Single window slot.** `/handoff` overwrote `.claude/terminal-window.id`, orphaning
  long-lived sessions. New append-only `scripts/cto/window-registry.sh`; `/send` and
  `/close-window` resolve through it, check liveness against Terminal, and **refuse to guess**
  when a repo has two live windows.

### Field-confirmed 2026-08-14 (acme-cto)

Clipboard send path (864-char paste into a live session, clipboard restored, no leakage),
tri-state send verification against a live transcript, detached `/vp-review` including a correct
exit-3 rerun, and `/peek`. Four fixes confirmed by a session that was not the one that wrote
them — which is the only kind of confirmation that counts for the send path, whose failure mode
lands outside the terminal.

### Guards added (they fail against the pre-fix code — verified)

- `scripts/cto/lint-skills.sh` — quoted-heredoc interpolation, anchor drift, and `!` blocks
  that use `$ROOT`/`$CTO_REGISTRY` without re-anchoring (each block is a separate shell).
  `--apply` syncs the canonical anchor.
- `scripts/agentic/test-vp-review-guards.sh` — 7 assertions on the verdict-output contract,
  including SIGTERM and SIGKILL mid-review, plus a negative control that reproduces the
  pre-fix code and confirms it *does* leave a zero-byte file.

### Item 8 — `sync-cto-home.sh` resolved its SOURCE tree from the caller's cwd

Reported by acme-cto while adopting the above. `TEMPLATE="$(git rev-parse --show-toplevel)"`
answers "which repo is the shell standing in" — but TEMPLATE is the tree we copy *from*. Run
from the CTO home (which the fleet-sync instructions require), TEMPLATE resolved to TARGET and
the script refused with "target is the template itself": an error naming the wrong cause. Now
resolved from `${BASH_SOURCE[0]}`, and the refusal prints both paths and where each came from.

Swept all 15 `git rev-parse --show-toplevel` sites in `scripts/`. **Fourteen are correct** —
they mean "the repo this script operates on", almost all in the `${VAR:-$(git …)}`
caller-overridable form. One was the bug. New **CHECK D** in `lint-skills.sh` encodes the
distinction: a cwd-resolved variable used as a copy *source* is flagged; the subject-repo idiom
is not. Verified precise — clean on the fixed tree, one finding when the bug is reintroduced.

### Also found while fixing (not in the report)

- `/peek` carried the same fatal heredoc bug as `/sprint-status`.
- `/sprint-accept` had a second `!` block using `$ROOT` from a previous block — always empty.
- Four acme dev repos still point `.cto-path` at the public template, so escalations route
  to the wrong home. `push-to-repos.sh` now rewrites `.cto-path` on every sync.
- `settings.devteam.json.template` wired five hooks; `push-to-repos.sh` installed three.

## 2026-08-14 — upstream mode for repos we don't own

`push-to-repos.sh --upstream` (auto-detected) installs the mechanism into a public OSS clone
without touching a single tracked file: contract to `CLAUDE.devteam.md` loaded by a SessionStart
hook, scaffolding excluded via `.git/info/exclude`, paths the upstream project tracks left
alone. Acceptance test is `git status --porcelain` being empty afterwards.

## 2026-08-11 — review engine is a project-start choice

`set-review-engine.sh` (validated writer), `gemini` quarantined to `subagent` with a warning,
engine asked once at `/setup` and `/new-project`, seeded and healed fleet-wide from the CTO
home's own `.review-engine`.
