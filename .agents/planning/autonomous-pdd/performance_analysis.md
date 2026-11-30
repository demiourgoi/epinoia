# Performance analysis: the autonomous-pdd live E2E session

## Question

The live E2E suite (`tests/skills/autonomous-pdd/test-e2e-autonomous-pdd.sh`)
takes roughly 10–15 minutes for a one-function program. Is a subagent
hanging, or is the Manager not polling fast enough?

## Answer

Neither. The session is dominated by model generation time, mostly the
advanced reviewer's `thinking = "max"` reasoning. Every subagent's span
matches the Manager's `self.wait` gap within about 5.6 seconds, which is the
Manager's next model call, so `self.wait` returns as soon as the subagent
finishes. There is no polling delay and no stuck subagent.

The skill targets complex changes, so this fixed orchestration and review
cost is expected. The E2E fixture is a smoke test, not a benchmark: a
one-function program still pays for the full design, review, and final-review
ceremony.

## Run analyzed

- Workspace: `.local/autonomous-pdd-e2e/e2e.iJX4DM` (kept by the suite)
- Session: `56859954-f8c1-b72b-1850-d9755b7c45da`
- Vibe: 3.1.5 (the image pin)
- Models: Manager and Coder `deepseek-v4-1-flash-1017` (`thinking = "max"`);
  Architect `mistral-large-4-0` (`thinking = "high"`); advanced Reviewer
  `zai-glm-5-3` (`thinking = "max"`); basic Reviewer `mistral-large-4-0`
  (`thinking = "max"`)
- Streamed session span: 849.7 s (~14.2 min), from the first to the last
  event in `container-clean.log`; the container lifetime is slightly longer
- Export: 61 steps, 2,364,429 input tokens (2,289,152 cached), 25,115 output
  tokens

## Method

- Parsed `container-clean.log` (the Manager's `--output streaming` stream)
  and measured the gaps between consecutive events.
- Parsed each subagent journal under
  `checkout.run/vibe/subagents/*/journal/*.jsonl`, pairing each
  `completion_succeeded` usage record with the `createdAt` of the next
  appended entry to attribute wall-clock time to generations.
- Read `checkout.run/vibe/logs/vibe.log` and `vibe-rs.log` for retries and
  denied tool calls.

## Where the time goes

| Component | Span | Share |
|---|---:|---:|
| Advanced reviewer — design review | 218.1 s | 25.7% |
| Advanced reviewer — final review | 161.2 s | 19.0% |
| Architect — design | 84.5 s | 9.9% |
| Advanced reviewer — step 1 review | 64.7 s | 7.6% |
| Coder — step 1 | 60.8 s | 7.2% |
| Architect — plan | 55.4 s | 6.5% |
| **Subagents total** | **644.6 s** | **75.9%** |
| Manager's own 61 model calls | ~205.1 s | 24.1% |
| **Total streamed session** | **849.7 s** | |

The Manager's `self.wait` is not the bottleneck. For the design review, the
Manager called `self.wait` at 18:11:02 and resumed at 18:14:43; the reviewer's
journal spans 18:11:00–18:14:38. The 5.6 s difference is the Manager's next
model call, not a polling interval.

## The dominant cost: advanced-reviewer reasoning

The advanced reviewer (`zai-glm-5-3`, `thinking = "max"`) spends most of its
time on a few enormous reasoning generations, not on tool calls. The review
files themselves are only 7.6–9.5 KB.

| Review | Wall time | Output tokens | Reasoning tokens | Input tokens |
|---|---:|---:|---:|---:|
| Design review | 60.2 s | 10,412 | 9,880 | 27,253 |
| Design review | 58.3 s | 10,787 | 8,634 | 38,199 |
| Final review | 54.5 s | 8,195 | 8,129 | 29,578 |
| Final review | 28.0 s | 443 | 311 | 20,859 |
| Final review | 27.2 s | 6,732 | 4,087 | 39,232 |
| Design review | 22.1 s | 2,898 | 2,749 | 16,083 |
| Design review | 18.5 s | 3,703 | 2,909 | 19,160 |
| Design review | 18.1 s | 2,603 | 2,506 | 13,153 |
| Step review | 19.9 s | 2,321 | 192 | 24,265 |
| Step review | 16.6 s | 3,310 | 3,273 | 20,913 |

The two largest design-review calls alone are 118.5 s, 54% of that review's
218.1 s. The reasoning tokens are the bulk of each generation; the visible
review text is a small fraction of the output.

The 28.0 s final-review call that produced only 443 output tokens is
consistent with a retried request (see below), not with model thinking.

## Secondary costs

### Manager overhead (~205 s, 24%)

The Manager makes 61 small model calls at roughly 3.4 s each. That includes
the phase reconstruction, self-verification (reading files and re-running
tests before committing), one commit turn per phase/round/step, and the
codebase-summary refresh. This is by design, but it is a real quarter of the
runtime.

### API 503 retries (at least ~17 s visible)

`vibe.log` records five `503 Service Unavailable` retries:

| Time (UTC) | Backoff | Upstream latency |
|---|---:|---:|
| 18:17:09 | 0.60 s | 2,511 ms |
| 18:17:41 | 1.40 s | 3,556 ms |
| 18:18:19 | 0.86 s | 641 ms |
| 18:18:51 | 1.22 s | 4,387 ms |
| 18:19:01 | 0.91 s | 642 ms |

The backoff and failed-request time alone are about 17 s, before counting the
successful retry. The 28.0 s final-review call above starts at 18:19:01, the
same second as the last retry, so it is likely one of these retries.

### Wasted turns on denied tool calls (~4 turns)

`vibe-rs.log` records four headless denials:

- `ls -R /home/agent/.vibe/agents` — bash touching a path outside the working
  directory, which needs an approval a headless run cannot give.
- `read_file /home/agent/.vibe` — `outside_workdir = "deny"`.
- `python3 ...; echo "exit=$?"; git status --porcelain` — the `$?` prevents
  Vibe from determining which files the command reads, so it asks for
  approval, which headless mode denies.
- `cd /workspace` — matches the `cd` denylist.

These cost about four turns (roughly 10–15 s). They are prompt-level
friction, not a hang.

## Logging change

The generated run configuration now sets Vibe's most verbose documented log
level for the whole session, which covers every agent:

- `skills/autonomous-pdd/harness/vibe/config.toml.tpl` — added
  `log_level = "DEBUG"`.
- `tests/skills/autonomous-pdd/fixtures/golden-run/config.toml` — updated the
  golden file.
- `tests/skills/autonomous-pdd/test-autonomous-pdd.sh` — added a regression
  assertion for `log_level = "DEBUG"`.

The key was validated against the pinned CLI: `vibe config schema` (Vibe
3.1.5) lists `log_level` as a top-level string property, so `DEBUG` is
schema-valid. A live session with the new key remains the E2E confirmation.

The log lands at `{checkout_root}.run/vibe/logs/vibe.log` on the host
(`/home/agent/.vibe/logs/vibe.log` in the container). The hermetic
autonomous-pdd suite passes: 646 tests, 0 failures.

## Reproducing the analysis

The suite keeps its workspace under `.local/autonomous-pdd-e2e/`. For a new
run:

1. Read `container-clean.log` for the Manager's event stream and timestamps.
2. Read `checkout.run/vibe/subagents/*/journal/*.jsonl` for each subagent's
   generations and tool calls.
3. Read `checkout.run/vibe/logs/vibe.log` (now at `DEBUG`) for retries,
   warnings, and the detailed session log.
4. Read `checkout.run/vibe/export.json` for the run-level token usage and
   step count.
