# Research: context-window degradation evidence and mitigation patterns

Why long agent contexts degrade, and why "fresh subagent + file handover"
(sub-agent handover through files) is the standard mitigation — the pattern the
rough idea applies to skills/autonomous-pdd.

## External sources

- Liu et al., "Lost in the Middle: How Language Models Use Long Contexts"
  (TACL 2024) — models under-use information in the middle of long inputs;
  retrieval-style placement matters. <https://arxiv.org/abs/2307.03172>
- Chroma research, "Context Rot" — measured degradation of LLM performance
  as input length grows even on capable models ("context rot": more tokens ≠
  more capability). <https://www.trychroma.com/research/context-rot>
- Anthropic engineering blog, "Effective context engineering for AI agents" —
  compaction, structured note-taking, subagent architectures, and multi-agent
  handover as the recommended patterns for long-horizon agent tasks.
  <https://www.anthropic.com/engineering/effective-context-engineering-for-ai-agents>
- Mistral Vibe CLI documentation — subagents and configuration reference
  (context limits, auto-compaction), as linked from
  `skills/autonomous-pdd/references/references.md`:
  <https://docs.mistral.ai/llms/vibe/code/cli/agents/llms.txt>,
  <https://docs.mistral.ai/llms/vibe/code/cli/configuration-reference/llms.txt>

## Evidence summary (external findings)

1. Long-context degradation is real and monotonic-ish: accuracy on
   long-context tasks drops as the input grows (lost-in-the-middle;
   context-rot measurements), so an agent whose context accumulates across
   many review rounds gets slower and less reliable exactly when the task is
   largest. (external: sources above)
2. Compaction (auto-summarization past a token threshold, Vibe's
   `auto_compact_threshold`) keeps a session alive but is lossy: details
   dropped early are gone, which is why the harness config reserves headroom
   (800k of a 1M window, AGENTS.md rule 10) instead of relying on compaction
   for correctness. (external config semantics + repo config)
3. The recommended pattern for long-horizon work is to keep the orchestrating
   context small and push work into fresh subagents whose only handover is
   durable state (files/artifacts), with the orchestrator reading back
   structured results. (external: Anthropic blog; matches the autonomous-pdd
   design where subagents cannot see the Manager's context and return minimal
   text while writing artifacts.)

## How this maps onto an autonomous-pdd run

```mermaid
flowchart LR
    subgraph ACC[Context accumulates (today, unbounded per spawn task)]
        R1[round 1 transcript] --> R2[round 2 transcript] --> R3[round 3 …] --> RN[round n]
    end
    subgraph MIT[Proposed: bounded instances + file handover]
        A1[Architect instance 1<br/>summary+honing+research] -->|writes| ART[PDD artifacts on disk<br/>summary.md, idea-honing.md,<br/>research/, git commits]
        A2[Architect instance 2<br/>fresh context] -->|reads| ART
        A2 -->|writes| DES[design + rebuttals]
        C1[Coder instance k] -->|reads plan+design+reviews| CODE[code + tests]
        RV1[Reviewer instance j] -->|reads artifact + all<br/>previous review rounds| REV[review-v{n}.md]
        ART & DES & CODE & REV -->|carry all state| NEXT[next fresh instance]
    end
```

Data flow of the handover (what crosses an instance boundary):

```mermaid
sequenceDiagram
    participant OLD as old instance (context about to be dropped)
    participant D as disk: {project_dir} + git log
    participant NEW as fresh instance (empty context)
    OLD->>D: writes artifacts (idea-honing, design-r{J}, review-v{n}, rebuttal, plan notes)
    OLD->>D: Manager commits with the phase grammar
    OLD-->>NEW: nothing (context is not transferable)
    NEW->>D: reads summary.md (params, phases, codebase-summary locations),<br/>latest artifacts, all previous review rounds for its artifact
    NEW->>D: appends its round; next respawn repeats the cycle
```

## Mitigation patterns considered

| Pattern | Mechanism | Fit for autonomous-pdd |
| --- | --- | --- |
| Deterministic respawn schedule (proposed) | Manager spawns a fresh instance of an agent config after `max_coding_rounds_per_coder` / `max_review_rounds_per_reviewer` delegations; state via PDD artifacts + git | Deterministic, hermetically testable, resume-safe (counts derivable from review files/commits); no dependence on tokenizer internals |
| Auto-compaction (already in harness) | Vibe summarizes past a token threshold (`auto_compact_threshold`, only on reviewer-advanced today) | Lossy; keep as safety net, not as the primary control; do not lower the 800k/1M values (AGENTS.md rule 10) |
| Context-size detection | Manager reads token usage from `export.json`/logs between rounds and respawns early | No reliable per-subagent in-session signal today; keep as a possible later *additional* trigger, not the default |
| Manager refresh | respawn the Manager session mid-run | Not needed: the Manager only exchanges short messages and commits; bounded by `--max-turns 400`; resume already reconstructs it from git |

Conclusion carried into the requirements: scheduled respawn of Architect
(split), Coder, and Reviewer instances with file-based handover is the right
default; compaction stays as the harness safety net; detection is future
work behind a seam.
