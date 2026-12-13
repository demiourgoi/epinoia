#!/usr/bin/env python3
"""Summarise an autonomous-pdd session from its container's event stream.

Usage:
  session_metrics.py report   --session-name NAME [options]
  session_metrics.py snapshot --container NAME [options]
  session_metrics.py git-hint --checkout-root DIR --session-name NAME

`report` resolves the container and the host directories for a session,
captures the container's stdout/stderr into a private temporary directory,
parses it, and writes the markdown report to
{checkout_root}/.agents/planning/{session_name}/pdd-session-metrics.md.
`snapshot` parses an event stream already on disk (used by the tests).
`git-hint` prints the `git add`/`git commit` commands for the report and
never runs them.

The only input is the container's log stream, so the report is harness
neutral: it assumes nothing about Vibe's or opencode's on-disk session
format. That costs the sections the stream does not carry (token usage and
context size); the report states which sections are missing and why.

Exit codes: 0 success; 2 bad parameters, an unresolvable container, or a
missing session directory; 3 a missing tool or a failed docker invocation.

Standard library only: this runs on hosts that have python3 and docker, not
necessarily anything else.
"""

from __future__ import annotations

import argparse
import json
import re
import subprocess
import sys
import tempfile
from collections import defaultdict
from dataclasses import dataclass, field
from datetime import UTC, datetime
from pathlib import Path

PROG = "session_metrics.py"

CONTAINER_CHECKOUT = "/workspace"
REPORT_NAME = "pdd-session-metrics.md"

# The commit grammar the Manager uses. Parsing it is what lets the report
# reconstruct the phase timeline without reading any session-journal format.
COMMIT_RE = re.compile(
    r"\[(?P<branch>[^\]]+)\s+(?P<sha>[0-9a-f]{7,40})\]\s+(?P<msg>PDD [^\n]+)"
)
PHASE_PATTERNS = (
    (re.compile(r"^PDD design review round (?P<n>\d+)$"), "design_review"),
    (re.compile(r"^PDD design for (?P<b>\S+)$"), "design"),
    (re.compile(r"^PDD implementation plan for (?P<b>\S+)$"), "plan"),
    (re.compile(r"^PDD implementation step (?P<n>\d+)$"), "step_impl"),
    (re.compile(r"^PDD code review step (?P<n>\d+) round (?P<r>\d+)$"), "step_review"),
    (re.compile(r"^PDD final review round (?P<n>\d+)$"), "final_review"),
    (re.compile(r"^PDD summary update$"), "summary"),
)

# ISO-8601 with a trailing Z, as `docker logs --timestamps` prefixes it.
TS_RE = re.compile(
    r"^(?P<ts>\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}(?:\.\d+)?Z)\s?(?P<rest>.*)$"
)


def die(status: int, message: str) -> None:
    print(f"{PROG}: {message}", file=sys.stderr)
    sys.exit(status)


def warn(message: str) -> None:
    print(f"{PROG}: warning: {message}", file=sys.stderr)


# --------------------------------------------------------------------------
# Event stream parsing
# --------------------------------------------------------------------------


@dataclass
class Event:
    """One normalised event from the container stream."""

    ts: datetime
    kind: str  # "json", "text", "empty"
    payload: dict = field(default_factory=dict)


@dataclass
class ParsedStream:
    events: list[Event]
    unparseable_lines: int
    total_lines: int
    first_ts: datetime | None
    last_ts: datetime | None

    @property
    def is_empty(self) -> bool:
        return not self.events


def parse_timestamp(raw: str) -> datetime:
    """Parse the timestamp docker prepends, normalising to UTC.

    Docker emits nanoseconds (nine fractional digits); Python's %f accepts at
    most six, so the fraction is truncated rather than rejected.
    """
    text = raw.rstrip("Z")
    date_part, _, frac = text.partition(".")
    base = datetime.strptime(date_part, "%Y-%m-%dT%H:%M:%S")
    if frac:
        micros = int((frac + "000000")[:6])
        base = base.replace(microsecond=micros)
    return base.replace(tzinfo=UTC)


def parse_stream(path: Path) -> ParsedStream:
    """Parse a `docker logs --timestamps` capture.

    Lines that are not timestamped (docker's own notices, partial writes) are
    skipped. A JSON line that does not parse is counted, not fatal: a torn
    final line is expected while the session is still writing.
    """
    events: list[Event] = []
    unparseable = 0
    total = 0
    for raw in path.read_text(errors="replace").splitlines():
        if not raw.strip():
            continue
        total += 1
        match = TS_RE.match(raw)
        if not match:
            continue
        try:
            ts = parse_timestamp(match.group("ts"))
        except ValueError:
            unparseable += 1
            continue
        rest = match.group("rest")
        if not rest.strip():
            events.append(Event(ts=ts, kind="empty"))
            continue
        if rest.lstrip().startswith("{"):
            try:
                payload = json.loads(rest)
            except json.JSONDecodeError:
                unparseable += 1
                continue
            events.append(Event(ts=ts, kind="json", payload=payload))
        else:
            events.append(Event(ts=ts, kind="text", payload={"text": rest}))
    return ParsedStream(
        events=events,
        unparseable_lines=unparseable,
        total_lines=total,
        first_ts=events[0].ts if events else None,
        last_ts=events[-1].ts if events else None,
    )


# --------------------------------------------------------------------------
# Normalisation: the minimal common subset across harnesses
# --------------------------------------------------------------------------


@dataclass
class ToolActivity:
    """One long-running Manager tool call, normalised across harnesses."""

    start: datetime
    end: datetime
    tool: str
    agent: str | None = None
    detail: str = ""

    @property
    def duration(self) -> float:
        return (self.end - self.start).total_seconds()


@dataclass
class Span:
    """A span attributed to one subagent: start of the delegation to its end."""

    start: datetime
    end: datetime
    agent: str

    @property
    def duration(self) -> float:
        return (self.end - self.start).total_seconds()


def _ms_to_dt(value: object) -> datetime | None:
    if isinstance(value, (int, float)) and value > 0:
        return datetime.fromtimestamp(value / 1000, tz=UTC)
    return None


def normalise(
    stream: ParsedStream,
) -> tuple[list[ToolActivity], list[Span], list[Event]]:
    """Reduce raw events to tool activities, subagent spans, and the rest.

    The normalisation is deliberately shallow: it keys off the two fields
    every harness that streams the Manager emits — a start time and a tool
    name — and ignores everything else. A payload without both is kept only
    as a timeline marker.
    """
    activities: list[ToolActivity] = []
    spawns: list[Span] = []
    markers: list[Event] = []
    pending: dict[str, ToolActivity] = {}

    for event in stream.events:
        if event.kind != "json":
            continue
        payload = event.payload
        title = payload.get("title") or ""
        detail = payload.get("detail") or {}
        tool = detail.get("toolName") or title
        started = _ms_to_dt(payload.get("createdAt")) or event.ts
        ended = _ms_to_dt(payload.get("updatedAt")) or started
        if payload.get("type") == "effect" and tool:
            call_id = payload.get("toolCallId") or payload.get("id") or ""
            activity = ToolActivity(
                start=started,
                end=ended,
                tool=str(tool),
                detail="",
            )
            input_data = detail.get("input") or {}
            if isinstance(input_data, dict):
                detail_text = (
                    input_data.get("agent_path")
                    or detail.get("agentName")
                    or input_data.get("command")
                    or ""
                )
                activity.detail = str(detail_text)[:120]
                # `agents.spawn` carries the name at detail.agentName;
                # `agents.send_message` carries it at input.agent_path.
                agent_ref = input_data.get("agent_path") or detail.get("agentName")
                activity.agent = str(agent_ref) if agent_ref else None
            if tool in ("agents.spawn", "agents.send_message"):
                agent_name = detail.get("agentName") or activity.agent or "unknown"
                pending[call_id] = activity
                activities.append(activity)
                spawns.append(Span(start=started, end=started, agent=str(agent_name)))
                continue
            activities.append(activity)
        else:
            markers.append(event)
    return activities, spawns, markers


def attribute_spans(activities: list[ToolActivity]) -> list[Span]:
    """Close each delegation span at the next `self.wait` that follows it.

    The Manager blocks on `self.wait` while a subagent works, so the wait's
    completion is the subagent's end. A delegation without a following wait
    (the run stopped mid-task) is closed at its own start and marked by the
    caller as unattributed.
    """
    spans: list[Span] = []
    delegations = [
        a for a in activities if a.tool in ("agents.spawn", "agents.send_message")
    ]
    waits = [a for a in activities if a.tool == "self.wait"]
    for i, delegation in enumerate(delegations):
        agent = delegation.agent or "unknown"
        following = [w for w in waits if w.start >= delegation.start]
        following.sort(key=lambda w: w.start)
        end = following[0].end if following else delegation.start
        # Ignore the wait that belongs to the next delegation.
        if i + 1 < len(delegations):
            nxt = delegations[i + 1]
            if nxt.start < end:
                end = nxt.start
        spans.append(Span(start=delegation.start, end=end, agent=agent))
    return spans


# --------------------------------------------------------------------------
# Phase reconstruction from commits
# --------------------------------------------------------------------------


@dataclass
class CommitEntry:
    ts: datetime
    sha: str
    message: str
    kind: str
    number: int | None = None
    round: int | None = None


def extract_commits(events: list[Event]) -> list[CommitEntry]:
    """Recover the committed phases from the Manager's bash output.

    The Manager commits with the documented grammar; its commit command's
    stdout in the stream carries `[branch sha] message`. This is the only
    phase signal in the log, and it is harness neutral because it is the
    Manager's own text.
    """
    commits: list[CommitEntry] = []
    seen: set[str] = set()
    for event in events:
        if event.kind != "json":
            continue
        payload = event.payload
        if payload.get("type") != "effect":
            continue
        state = payload.get("state") or {}
        output = state.get("outputText") or ""
        for match in COMMIT_RE.finditer(output):
            sha = match.group("sha")
            msg = match.group("msg").strip()
            if sha in seen:
                continue
            seen.add(sha)
            kind, number, rnd = classify_commit(msg)
            commits.append(
                CommitEntry(
                    ts=event.ts,
                    sha=sha,
                    message=msg,
                    kind=kind,
                    number=number,
                    round=rnd,
                )
            )
    commits.sort(key=lambda c: c.ts)
    return commits


def classify_commit(message: str) -> tuple[str, int | None, int | None]:
    for pattern, kind in PHASE_PATTERNS:
        match = pattern.match(message)
        if match:
            number = None
            rnd = None
            if "n" in pattern.groupindex:
                number = int(match.group("n"))
            if "r" in pattern.groupindex:
                rnd = int(match.group("r"))
            return kind, number, rnd
    return "other", None, None


# --------------------------------------------------------------------------
# Metrics
# --------------------------------------------------------------------------


@dataclass
class Phase:
    label: str
    start: datetime
    end: datetime
    kind: str
    step: int | None = None
    round: int | None = None

    @property
    def duration(self) -> float:
        return (self.end - self.start).total_seconds()


@dataclass
class Metrics:
    stream: ParsedStream
    activities: list[ToolActivity]
    spans: list[Span]
    commits: list[CommitEntry]
    phases: list[Phase]
    container: str
    container_state: str | None
    container_started: datetime | None

    @property
    def span_seconds(self) -> float:
        if not self.stream.first_ts or not self.stream.last_ts:
            return 0.0
        return (self.stream.last_ts - self.stream.first_ts).total_seconds()

    def span_by_agent(self) -> dict[str, float]:
        totals: dict[str, float] = defaultdict(float)
        for span in self.spans:
            if span.duration > 0:
                totals[span.agent] += span.duration
        return dict(totals)

    def wait_seconds(self) -> float:
        return sum(a.duration for a in self.activities if a.tool == "self.wait")

    def manager_seconds(self) -> float:
        """Non-wait time in the Manager's own stream: its model calls."""
        total = self.span_seconds
        return max(0.0, total - self.wait_seconds())

    def current_step(self) -> int | None:
        steps = [p.step for p in self.phases if p.step is not None]
        if not steps:
            return None
        completed = [c.number for c in self.commits if c.kind == "step_impl"]
        numbers = [n for n in completed if n is not None]
        if not numbers:
            return 1
        return max(numbers)

    def step_status(self) -> dict[int, str]:
        """done/current/pending per step number."""
        planned = [p.step for p in self.phases if p.step is not None]
        if not planned:
            return {}
        total = max(planned)
        current = self.current_step() or 1
        status: dict[int, str] = {}
        for step in range(1, total + 1):
            if step < current:
                status[step] = "done"
            elif step == current:
                status[step] = "current"
            else:
                status[step] = "pending"
        return status


def build_phases(commits: list[CommitEntry], end_ts: datetime | None) -> list[Phase]:
    if not commits:
        return []
    phases: list[Phase] = []
    for i, commit in enumerate(commits):
        end = commits[i + 1].ts if i + 1 < len(commits) else (end_ts or commit.ts)
        step = commit.number if commit.kind in ("step_impl", "step_review") else None
        # Reuse `round` for the design-review number so the label keeps it.
        rnd = commit.round
        if commit.kind == "design_review":
            rnd = commit.number
        phases.append(
            Phase(
                label=commit.message,
                start=commit.ts,
                end=end,
                kind=commit.kind,
                step=step,
                round=rnd,
            )
        )
    return phases


# --------------------------------------------------------------------------
# Snapshot capture
# --------------------------------------------------------------------------


def run_capture(
    argv: list[str], timeout: int = 300
) -> subprocess.CompletedProcess[bytes]:
    try:
        return subprocess.run(argv, capture_output=True, timeout=timeout, check=False)
    except FileNotFoundError:
        die(3, f"{argv[0]} not found on PATH")
    except subprocess.TimeoutExpired:
        die(3, f"{' '.join(argv)} timed out after {timeout}s")
    raise AssertionError("unreachable")


def resolve_container(session_name: str) -> str:
    """Find the live container for a session by exact or suffixed name.

    The launcher names the container after the sanitised branch and appends
    `-N` when that name is taken, so the session name alone is ambiguous.
    Matching the live container set keeps the resolution honest: a stale
    session with no container fails instead of reporting another run's log.
    """
    result = run_capture(["docker", "ps", "-a", "--format", "{{.Names}}"])
    assert isinstance(result, subprocess.CompletedProcess)
    if result.returncode != 0:
        details = result.stderr.decode(errors="replace").strip()
        die(3, f"cannot list Docker containers: {details or 'docker failed'}")
    names = [n.strip() for n in result.stdout.decode().splitlines() if n.strip()]
    for name in names:
        if name == session_name:
            return name
    suffixed = sorted(
        (n for n in names if re.fullmatch(rf"{re.escape(session_name)}-\d+", n)),
        key=lambda n: int(n.rsplit("-", 1)[1]),
    )
    if suffixed:
        return suffixed[0]
    die(
        2,
        f"no Docker container matches session '{session_name}' "
        f"(expected '{session_name}' or '{session_name}-N'); "
        "is the session still registered with docker?",
    )
    raise AssertionError("unreachable")


def container_state(container: str) -> tuple[str, datetime | None]:
    result = run_capture(
        ["docker", "inspect", "--format", "{{json .State}}", container]
    )
    assert isinstance(result, subprocess.CompletedProcess)
    if result.returncode != 0:
        return "unknown", None
    try:
        state = json.loads(result.stdout.decode() or "{}")
    except json.JSONDecodeError:
        return "unknown", None
    status = str(state.get("Status") or "unknown")
    started = None
    if state.get("StartedAt"):
        try:
            started = datetime.fromisoformat(str(state["StartedAt"]))
        except ValueError:
            started = None
    return status, started


def capture_snapshot(container: str, work_dir: Path) -> Path:
    """Capture the container log into the private work directory."""
    target = work_dir / "container.log"
    with target.open("wb") as handle:
        result = subprocess.run(
            ["docker", "logs", "--timestamps", container],
            stdout=handle,
            stderr=subprocess.STDOUT,
            timeout=600,
            check=False,
        )
    if result.returncode != 0:
        die(3, f"docker logs failed for {container} (exit {result.returncode})")
    return target


def default_checkout_root(session_name: str, project_git_repo: str) -> Path:
    """Mirror create_project.py's default checkout location."""
    if project_git_repo:
        repo = Path(project_git_repo)
    else:
        result = subprocess.run(
            ["git", "rev-parse", "--show-toplevel"],
            capture_output=True,
            text=True,
            check=False,
        )
        if result.returncode != 0 or not result.stdout.strip():
            die(
                2,
                "cannot determine the source repository: pass --checkout-root "
                "or --project-git-repo",
            )
        repo = Path(result.stdout.strip())
    repo = repo.resolve()
    return repo.parent / f"{repo.name}-checkouts" / session_name


def project_dir_for(checkout_root: Path, session_name: str) -> Path:
    return checkout_root / ".agents" / "planning" / session_name


# --------------------------------------------------------------------------
# Rendering
# --------------------------------------------------------------------------


def fmt_hms(seconds: float) -> str:
    if seconds < 60:
        return f"{seconds:.0f}s"
    if seconds < 3600:
        return f"{seconds / 60:.1f} min"
    return f"{seconds / 3600:.2f} h"


def fmt_ts(ts: datetime | None) -> str:
    return ts.strftime("%Y-%m-%d %H:%M:%S UTC") if ts else "unknown"


def mermaid_ts(ts: datetime) -> str:
    return ts.strftime("%Y-%m-%d %H:%M:%S")


def render_gantt(metrics: Metrics) -> str:
    lines = [
        "```mermaid",
        "gantt",
        f"    title {metrics.container}: {fmt_hms(metrics.span_seconds)} session",
        "    dateFormat YYYY-MM-DD HH:mm:ss",
        "    axisFormat %H:%M",
        "    tickInterval 1h",
    ]
    status = metrics.step_status()
    current = metrics.current_step()
    section = None
    for phase in metrics.phases:
        if phase.kind in ("design", "design_review"):
            heading = "Design"
        elif phase.kind == "plan":
            heading = "Plan"
        elif phase.step is not None:
            if phase.kind == "step_impl":
                state = status.get(phase.step, "pending")
                heading = f"Step {phase.step}" + (
                    " (in progress)" if state == "current" else ""
                )
            else:
                heading = f"Step {phase.step}"
        elif phase.kind == "final_review":
            heading = "Final review"
        else:
            heading = "Summary"
        if heading != section:
            lines.append(f"    section {heading}")
            section = heading
        seconds = max(1, int(phase.duration))
        label = gantt_label(phase)
        task_id = f"{phase.kind}{phase.step or ''}_{phase.round or ''}"
        lines.append(f"    {label} :{task_id}, {mermaid_ts(phase.start)}, {seconds}s")
    if current is not None:
        lines.append("")
        lines.append(f"    %% current step: {current}")
    lines.append("```")
    return "\n".join(lines)


def gantt_label(phase: Phase) -> str:
    if phase.kind == "design":
        return "Design phase"
    if phase.kind == "design_review":
        return f"Design review {phase.round or ''}".strip()
    if phase.kind == "plan":
        return "Implementation plan"
    if phase.kind == "step_impl":
        return "Implement"
    if phase.kind == "step_review":
        return f"Review round {phase.round or ''}".strip()
    if phase.kind == "final_review":
        return f"Final review {phase.round or ''}".strip()
    return "Summary update"


def render_agent_chart(metrics: Metrics) -> str:
    by_agent = metrics.span_by_agent()
    names = list(by_agent.keys())
    values = [int(by_agent[name]) for name in names]
    peak = max(values) if values else 1
    labels = ", ".join(json.dumps(n) for n in names)
    return "\n".join(
        [
            "```mermaid",
            "xychart-beta",
            '    title "Active time by subagent (seconds)"',
            f"    x-axis [{labels}]",
            f'    y-axis "Seconds" 0 --> {int(peak * 1.15) or 1}',
            f"    bar [{', '.join(str(v) for v in values)}]",
            "```",
        ]
    )


def render_time_pie(metrics: Metrics) -> str:
    waits = metrics.wait_seconds()
    manager = metrics.manager_seconds()
    return "\n".join(
        [
            "```mermaid",
            f"pie title Where the {fmt_hms(metrics.span_seconds)} went",
            f'    "Subagent work (Manager waiting)" : {int(waits)}',
            f'    "Manager own turns" : {int(manager)}',
            "```",
        ]
    )


def render_flowchart(metrics: Metrics) -> str:
    status = metrics.step_status()
    current = metrics.current_step()
    orders = sorted(status)
    lines = ["```mermaid", "flowchart TD"]
    lines.append("    S([Start]) --> D[Design]")
    lines.append("    D --> DR[Design reviews]")
    lines.append("    DR --> P[Implementation plan]")
    if orders:
        previous = "P"
        for step in orders:
            node = f"S{step}"
            lines.append(f"    {previous} --> {node}[Step {step}]")
            previous = node
        lines.append(f"    {previous} --> FR[Final review]")
    else:
        lines.append("    P --> FR[Final review]")
    lines.append("    FR --> CS[Summary and PR summary]")
    lines.append("    CS --> E([End])")
    done, pending = [], []
    for step, state in status.items():
        if state == "done":
            done.append(f"S{step}")
        elif state == "pending":
            pending.append(f"S{step}")
    lines.append("    classDef done fill:#dfd,stroke:#2a2,stroke-width:2px")
    lines.append(
        "    classDef current fill:#ffd,stroke:#d80,stroke-width:4px,font-weight:bold"
    )
    lines.append("    classDef pending fill:#eee,stroke:#999")
    if done:
        lines.append(f"    class {','.join(done)} done")
    if current is not None and f"S{current}" in [f"S{s}" for s in orders]:
        lines.append(f"    class S{current} current")
    if pending:
        lines.append(f"    class {','.join(pending)} pending")
    lines.append("```")
    return "\n".join(lines)


def render_report(metrics: Metrics) -> str:
    stream = metrics.stream
    by_agent = metrics.span_by_agent()
    span_total = metrics.span_seconds
    waits = metrics.wait_seconds()
    manager = metrics.manager_seconds()
    orders = metrics.step_status()
    current = metrics.current_step()

    lines: list[str] = []
    lines.append("# PDD session metrics")
    lines.append("")
    lines.append("## Snapshot")
    lines.append("")
    lines.append(
        f"- Container: `{metrics.container}` ({metrics.container_state or 'unknown'})"
    )
    if metrics.container_started:
        lines.append(f"- Container started: {fmt_ts(metrics.container_started)}")
    lines.append(
        f"- Stream span: {fmt_ts(stream.first_ts)} to {fmt_ts(stream.last_ts)}"
    )
    lines.append(
        f"- Analysed events: {len(stream.events)} of {stream.total_lines} lines"
    )
    if stream.unparseable_lines:
        lines.append(
            f"- Unparseable lines: {stream.unparseable_lines} (expected while the "
            "session is still writing; the report is a snapshot up to the last "
            "complete event)"
        )
    lines.append("")
    if current is not None:
        lines.append(f"**Current step: {current}.**")
        lines.append("")

    lines.append("## Quick overview")
    lines.append("")
    lines.append(
        f"The session spans {fmt_hms(span_total)}. The Manager spends "
        f"{fmt_hms(waits)} ({pct(waits, span_total)}%) waiting for subagents and "
        f"{fmt_hms(manager)} ({pct(manager, span_total)}%) in its own turns."
    )
    lines.append("")
    lines.append("### Time by subagent")
    lines.append("")
    lines.append(render_agent_chart(metrics))
    lines.append("")
    lines.append("### Where the time went")
    lines.append("")
    lines.append(render_time_pie(metrics))
    lines.append("")
    lines.append("### Phase timeline")
    lines.append("")
    lines.append(render_gantt(metrics))
    lines.append("")
    lines.append("### PDD flow")
    lines.append("")
    lines.append(render_flowchart(metrics))
    lines.append("")

    lines.append("## Phases")
    lines.append("")
    if metrics.phases:
        lines.append("| Phase | Start | Duration | Share |")
        lines.append("|---|---|---:|---:|")
        for phase in metrics.phases:
            lines.append(
                f"| {phase.label} | {phase.start.strftime('%H:%M')} | "
                f"{fmt_hms(phase.duration)} | {pct(phase.duration, span_total)}% |"
            )
    else:
        lines.append("No `PDD ...` commits found in the stream.")
    lines.append("")

    lines.append("## Subagent time")
    lines.append("")
    if by_agent:
        lines.append("| Subagent | Active | Share |")
        lines.append("|---|---:|---:|")
        for agent, seconds in sorted(by_agent.items(), key=lambda kv: -kv[1]):
            lines.append(
                f"| {agent} | {fmt_hms(seconds)} | {pct(seconds, span_total)}% |"
            )
        lines.append(f"| **Total** | **{fmt_hms(sum(by_agent.values()))}** | |")
    else:
        lines.append("No subagent delegations found in the stream.")
    lines.append("")

    lines.append("## Not available from the container stream")
    lines.append("")
    lines.append(
        "Token usage, per-model reasoning tokens, context size, and compaction "
        "events live in the harness's on-disk session state, not in the "
        "container's stdout. This report deliberately reads only the stream so "
        "it stays harness neutral; those sections are omitted rather than "
        "guessed."
    )
    lines.append("")

    lines.append("## Commits")
    lines.append("")
    if metrics.commits:
        lines.append("| Time | Commit | Message |")
        lines.append("|---|---|---|")
        for commit in metrics.commits:
            lines.append(
                f"| {commit.ts.strftime('%H:%M')} | `{commit.sha}` | {commit.message} |"
            )
    else:
        lines.append("No commits found in the stream.")
    lines.append("")

    lines.append("## Next step")
    lines.append("")
    if current is None:
        lines.append("- No implementation step has started yet.")
    else:
        state = orders.get(current, "pending")
        lines.append(f"- Step {current} is **{state}**.")
    if orders:
        done = [s for s, st in orders.items() if st == "done"]
        lines.append(f"- Steps done: {', '.join(map(str, done)) if done else 'none'}.")
    lines.append("")
    return "\n".join(lines)


def pct(part: float, whole: float) -> str:
    if whole <= 0:
        return "0.0"
    return f"{100 * part / whole:.1f}"


# --------------------------------------------------------------------------
# Subcommands
# --------------------------------------------------------------------------


def build_metrics(
    stream_path: Path, container: str, state: str | None, started: datetime | None
) -> Metrics:
    stream = parse_stream(stream_path)
    if stream.is_empty:
        die(2, f"no timestamped events in {stream_path}; is the container log empty?")
    activities, _spawns, markers = normalise(stream)
    spans = attribute_spans(activities)
    commits = extract_commits(stream.events)
    phases = build_phases(commits, stream.last_ts)
    return Metrics(
        stream=stream,
        activities=activities,
        spans=spans,
        commits=commits,
        phases=phases,
        container=container,
        container_state=state,
        container_started=started,
    )


def cmd_report(args: argparse.Namespace) -> int:
    session_name = args.session_name
    container = args.container or resolve_container(session_name)
    state, started = container_state(container)

    checkout_root = (
        Path(args.checkout_root).resolve()
        if args.checkout_root
        else default_checkout_root(session_name, args.project_git_repo)
    )
    project_dir = project_dir_for(checkout_root, session_name)
    if not project_dir.is_dir():
        die(
            2,
            f"PDD project directory not found: {project_dir}; pass --checkout-root "
            "if the session uses a non-default layout",
        )

    # The snapshot is captured into a private temp dir and analysed there:
    # the checkout is live-mounted into the container, so nothing may be
    # written inside it while the Manager is still working.
    with tempfile.TemporaryDirectory(prefix="pdd-metrics-") as tmp:
        stream_path = capture_snapshot(container, Path(tmp))
        metrics = build_metrics(stream_path, container, state, started)
        report = render_report(metrics)

    target = project_dir / REPORT_NAME
    tmp_target = target.with_suffix(target.suffix + ".tmp")
    tmp_target.write_text(report)
    tmp_target.replace(target)
    print(f"wrote {target}")

    if args.print_git_hint:
        print()
        print(render_git_hint(checkout_root, session_name, metrics))
    return 0


def render_git_hint(checkout_root: Path, session_name: str, metrics: Metrics) -> str:
    rel = f".agents/planning/{session_name}/{REPORT_NAME}"
    snapshot = (
        metrics.stream.last_ts.strftime("%Y-%m-%dT%H:%M:%SZ")
        if metrics.stream.last_ts
        else "unknown"
    )
    return "\n".join(
        [
            "# Not run by this skill: review, then commit the report yourself.",
            f"cd {shlex_quote(str(checkout_root))}",
            f"git add -f {shlex_quote(rel)}",
            f'git commit -m "PDD session metrics for {session_name} '
            f'(snapshot {snapshot})"',
        ]
    )


def shlex_quote(text: str) -> str:
    import shlex

    return shlex.quote(text)


def cmd_snapshot(args: argparse.Namespace) -> int:
    stream_path = Path(args.stream)
    if not stream_path.is_file():
        die(2, f"event stream not found: {stream_path}")
    metrics = build_metrics(stream_path, args.container, None, None)
    report = render_report(metrics)
    if args.output:
        Path(args.output).write_text(report)
        print(f"wrote {args.output}")
    else:
        sys.stdout.write(report)
    return 0


def cmd_git_hint(args: argparse.Namespace) -> int:
    checkout_root = Path(args.checkout_root).resolve()
    project_dir = project_dir_for(checkout_root, args.session_name)
    if not (project_dir / REPORT_NAME).is_file():
        die(2, f"report not found: {project_dir / REPORT_NAME}; run `report` first")
    rel = f".agents/planning/{args.session_name}/{REPORT_NAME}"
    mtime = (project_dir / REPORT_NAME).stat().st_mtime
    snapshot = datetime.fromtimestamp(mtime, tz=UTC).strftime("%Y-%m-%dT%H:%M:%SZ")
    print("# Not run by this skill: review, then commit the report yourself.")
    print(f"cd {shlex_quote(str(checkout_root))}")
    print(f"git add -f {shlex_quote(rel)}")
    print(
        f'git commit -m "PDD session metrics for {args.session_name} '
        f'(snapshot {snapshot})"'
    )
    return 0


def parse_args(argv: list[str]) -> argparse.Namespace:
    parser = argparse.ArgumentParser(
        prog=PROG,
        description="Summarise an autonomous-pdd session from its container log.",
    )
    sub = parser.add_subparsers(dest="command", required=True)

    report = sub.add_parser("report", help="capture and write the report")
    report.add_argument("--session-name", required=True)
    report.add_argument("--container", default="", help="override container resolution")
    report.add_argument("--checkout-root", default="")
    report.add_argument("--project-git-repo", default="")
    report.add_argument("--print-git-hint", action="store_true")
    report.set_defaults(func=cmd_report)

    snapshot = sub.add_parser("snapshot", help="render a report from an event stream")
    snapshot.add_argument("--stream", required=True)
    snapshot.add_argument("--container", default="session")
    snapshot.add_argument("--output", default="")
    snapshot.set_defaults(func=cmd_snapshot)

    hint = sub.add_parser("git-hint", help="print git commands for an existing report")
    hint.add_argument("--checkout-root", required=True)
    hint.add_argument("--session-name", required=True)
    hint.set_defaults(func=cmd_git_hint)

    return parser.parse_args(argv)


def main(argv: list[str] | None = None) -> int:
    args = parse_args(sys.argv[1:] if argv is None else argv)
    return int(args.func(args))


if __name__ == "__main__":
    sys.exit(main())
