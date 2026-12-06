#!/usr/bin/env bash
# Hermetic tests for skills/autonomous-pdd-spec-kit: the workflow definition's
# structure and verdict wiring, the PDD scaffold with its run-context contract,
# the run-config generator and launcher (docker stubbed), the image build
# guards, and the container entrypoint's prepare/resume logic (specify
# stubbed). No network, no model calls.
set -u
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

rm -rf "$WORK_DIR"
mkdir -p "$FIXTURES"

group "workflow: structure"

# Every step id is unique and contains no ':' (reserved by the engine).
IDS_FILE="$WORK_DIR/step-ids.txt"
grep -oE '^\s*- id: [A-Za-z0-9][A-Za-z0-9_-]*' "$WORKFLOW_YML" \
    | sed 's/.*- id: //' | sort > "$IDS_FILE"
if grep -q ':' "$IDS_FILE"; then
    fail "no step id contains a colon"
else
    ok "no step id contains a colon"
fi
DUPLICATES="$(uniq -d < "$IDS_FILE" | tr -d '[:space:]')"
assert_eq "" "$DUPLICATES" "every step id is unique"
TOTAL_IDS="$(wc -l < "$IDS_FILE" | tr -d ' ')"
[[ "$TOTAL_IDS" -ge 20 ]]
if [[ $? -eq 0 ]]; then
    ok "the workflow declares $TOTAL_IDS steps"
else
    fail "the workflow declares too few steps ($TOTAL_IDS)"
fi

# Every loop carries a single-block condition and a literal max_iterations.
LOOPS="$(grep -cE '^\s*- id: (design-review|implement|impl-review|final-review)$' "$WORKFLOW_YML")"
assert_eq 4 "$LOOPS" "the workflow has four review/implementation loops"
for LOOP in design-review implement impl-review final-review; do
    if awk -v id="$LOOP" '
        $0 ~ "^[ ]*- id: "id"$" { inside = 1 }
        inside && /max_iterations:/ {
            if ($0 ~ /max_iterations: [0-9]+$/) { print "int"; exit }
            print "bad"; exit
        }
    ' "$WORKFLOW_YML" | grep -q int; then
        ok "$LOOP has a literal integer max_iterations"
    else
        fail "$LOOP has a literal integer max_iterations"
    fi
done

# The loop conditions reference the budget inputs and the verdict guards.
for PAIR in \
    "design-review:max_design_review_rounds" \
    "impl-review:max_impl_step_review_rounds" \
    "final-review:max_final_review_rounds"; do
    LOOP="${PAIR%%:*}"
    INPUT="${PAIR##*:}"
    if awk -v id="$LOOP" -v input="$INPUT" '
        $0 ~ "^[ ]*- id: "id"$" { inside = 1; captured = "" }
        inside && /^ *steps:/ { print captured; exit }
        inside { captured = captured $0 }
    ' "$WORKFLOW_YML" | grep -q "inputs.$INPUT" &&
        awk -v id="$LOOP" '
            $0 ~ "^[ ]*- id: "id"$" { inside = 1; captured = "" }
            inside && /^ *steps:/ { print captured; exit }
            inside { captured = captured $0 }
        ' "$WORKFLOW_YML" | grep -q "stdout_truncated"; then
        ok "$LOOP condition uses $INPUT and the truncation guard"
    else
        fail "$LOOP condition uses $INPUT and the truncation guard"
    fi
done

# The round counters derive from the artifacts on disk.
if grep -q 'grep -c' "$WORKFLOW_YML" && \
    grep -q 'output_format: json' "$WORKFLOW_YML"; then
    ok "round counters are shell steps with JSON output"
else
    fail "round counters are shell steps with JSON output"
fi

group "workflow: dispatch and verdicts"

# Coding steps run on vibe; review steps on opencode with a model input.
if grep -qE '^\s*integration: vibe$' "$WORKFLOW_YML" && \
    grep -qE '^\s*integration: opencode$' "$WORKFLOW_YML"; then
    ok "steps dispatch to both vibe and opencode"
else
    fail "steps dispatch to both vibe and opencode"
fi
if grep -q 'model: "{{ inputs.reviewer_model }}"' "$WORKFLOW_YML"; then
    ok "review steps forward reviewer_model"
else
    fail "review steps forward reviewer_model"
fi
if grep -q 'default: "mistral/zai-glm-5-3#max"' "$WORKFLOW_YML"; then
    ok "the reviewer_model default carries the #max effort suffix"
else
    fail "the reviewer_model default carries the #max effort suffix"
fi

# Every verdict step is captured and asks for exactly the two verdict lines.
VERDICT_STEPS="$(grep -cE '^[[:space:]]*- id: (design-verdict|impl-review-verdict|final-verdict)$' "$WORKFLOW_YML")"
assert_eq 3 "$VERDICT_STEPS" "three verdict steps exist"
READY_LINES="$(grep -cE '^[[:space:]]+VERDICT: READY$' "$WORKFLOW_YML")"
assert_eq 3 "$READY_LINES" "three prompts end with VERDICT: READY"
BLOCKED_LINES="$(grep -cE '^[[:space:]]+VERDICT: BLOCKED$' "$WORKFLOW_YML")"
assert_eq 3 "$BLOCKED_LINES" "three prompts end with VERDICT: BLOCKED"
if awk '/- id: (design-verdict|impl-review-verdict|final-verdict)/ { step = $3 }
    step && /capture: true/ { print step; step = "" }' "$WORKFLOW_YML" \
    | sort | uniq | wc -l | grep -q 3; then
    ok "every verdict step captures its output"
else
    fail "every verdict step captures its output"
fi

# The optional human gate is wired to its verdict input and aborts on reject.
if grep -q 'verdict_input: final_gate_verdict' "$WORKFLOW_YML" && \
    grep -q 'enable_final_gate' "$WORKFLOW_YML" && \
    grep -q 'on_reject: abort' "$WORKFLOW_YML"; then
    ok "the final gate is input-driven and aborts on reject"
else
    fail "the final gate is input-driven and aborts on reject"
fi

# A budget exhausted by a timeout must be recorded: each budget note fires on
# the exact inverse of the loop's clean-exit condition, not only on an
# explicit BLOCKED verdict.
for NOTE in design-budget-note impl-budget-note final-budget-note; do
    if awk -v id="$NOTE" '
        $0 ~ "^[ ]*- id: "id"$" { inside = 1; captured = "" }
        inside && /- id: .*-shell$/ { print captured; exit }
        inside { captured = captured $0 }
    ' "$WORKFLOW_YML" | grep -q "VERDICT: READY" &&
        awk -v id="$NOTE" '
            $0 ~ "^[ ]*- id: "id"$" { inside = 1; captured = "" }
            inside && /- id: .*-shell$/ { print captured; exit }
            inside { captured = captured $0 }
        ' "$WORKFLOW_YML" | grep -q "timed_out"; then
        ok "$NOTE records a timeout-exhausted budget too"
    else
        fail "$NOTE records a timeout-exhausted budget too"
    fi
done

# The implementation-step prompt pins both reply tokens, so a DONE reply
# that mentions STEP in prose cannot trigger a phantom review round.
if grep -q "The words STEP and DONE must each appear exactly once" \
    "$WORKFLOW_YML"; then
    ok "the impl-step prompt pins STEP and DONE to the final line"
else
    fail "the impl-step prompt pins STEP and DONE to the final line"
fi

# Every review prompt and the reviewer persona carry the fresh-instance
# handover rule: a reviewer writing round N reads all earlier review files
# for the artifact and their rebuttals first, so findings rebutted with
# evidence are never re-raised by an amnesiac fresh instance.
TRAIL_HINTS=$(grep -c "you are a fresh instance" "$WORKFLOW_YML")
assert_eq 3 "$TRAIL_HINTS" "the three review prompts carry the fresh-instance trail rule"
if grep -q "review file for the same artifact and its" \
    "$SKILL_DIR/personas/reviewer.md"; then
    ok "the reviewer persona carries the fresh-instance trail rule"
else
    fail "the reviewer persona carries the fresh-instance trail rule"
fi
if grep -q "earlier review file for the same artifact" \
    "$SCAFFOLD"; then
    ok "the scaffold's run-context contract carries the trail rule"
else
    fail "the scaffold's run-context contract carries the trail rule"
fi

group "scaffold: guards"

new_repo "$FIXTURES/source"
ROUGH="$FIXTURES/rough-idea.md"
printf '# Rough idea\n\nAdd a login page.\n' > "$ROUGH"

run python3 "$SCAFFOLD" --checkout-root "$FIXTURES/nowhere" \
    --project-git-branch feature/login --rough-idea-path "$ROUGH"
assert_rc 2 "missing checkout exits 2"

# A branch creates a checkout-shaped working tree the scaffold accepts.
git -C "$FIXTURES/source" checkout -q -b feature/login
run python3 "$SCAFFOLD" --checkout-root "$FIXTURES/source" \
    --project-git-branch feature/other --rough-idea-path "$ROUGH"
assert_rc 2 "wrong branch exits 2"

run python3 "$SCAFFOLD" --checkout-root "$FIXTURES/source" \
    --project-git-branch feature/login --rough-idea-path "$FIXTURES/missing.md"
assert_rc 2 "missing rough idea exits 2"

group "scaffold: artifacts"

run python3 "$SCAFFOLD" --checkout-root "$FIXTURES/source" \
    --project-git-branch feature/login --rough-idea-path "$ROUGH" \
    --max-design-review-rounds 4 --max-impl-step-review-rounds 3 \
    --max-final-review-rounds 2 --reviewer-model mistral/some-model \
    --enable-final-gate
assert_rc 0 "scaffold exits 0"
assert_out_grep '^PDD project setup for feature/login$' \
    "prints the initial commit message"

PROJECT="$FIXTURES/source/.agents/planning/feature/login"
for ENTRY in rough-idea.md idea-honing.md summary.md run-context.md \
    research design implementation; do
    if [[ -e "$PROJECT/$ENTRY" ]]; then
        ok "creates $ENTRY"
    else
        fail "creates $ENTRY"
    fi
done

run grep -q 'max_design_review_rounds' "$PROJECT/summary.md"
assert_rc 0 "summary.md records the design budget"
run grep -q 'mistral/some-model' "$PROJECT/summary.md"
assert_rc 0 "summary.md records the reviewer model"

for NEEDLE in 'PDD intake for feature/login' \
    'VERDICT: READY' 'VERDICT: BLOCKED' \
    'git log --oneline' 'lint-markdown' 'fully unattended'; do
    if grep -qF "$NEEDLE" "$PROJECT/run-context.md"; then
        ok "run-context.md covers: $NEEDLE"
    else
        fail "run-context.md covers: $NEEDLE"
    fi
done

# A non-empty project directory is never overwritten.
run python3 "$SCAFFOLD" --checkout-root "$FIXTURES/source" \
    --project-git-branch feature/login --rough-idea-path "$ROUGH"
assert_rc 2 "a non-empty project directory exits 2"

group "scaffold: skill installation guard"

# Move the personas away; the scaffold must refuse before writing anything.
mv "$SKILL_DIR/personas" "$WORK_DIR/personas.bak"
run python3 "$SCAFFOLD" --checkout-root "$FIXTURES/source" \
    --project-git-branch feature/gate --rough-idea-path "$ROUGH"
assert_rc 3 "missing persona files exit 3"
mv "$WORK_DIR/personas.bak" "$SKILL_DIR/personas"

group "gen_container_config: parameter record"

run python3 "$GEN_CONFIG" --checkout-root "$FIXTURES/source"
assert_rc 2 "a missing branch exits 2"
run_split python3 "$GEN_CONFIG" \
    --checkout-root "$FIXTURES/nowhere" --project-git-branch feature/login
assert_rc 2 "a missing checkout exits 2"
run_in "$FIXTURES/source" python3 "$GEN_CONFIG" \
    --checkout-root "$FIXTURES/source" --project-git-branch feature/login \
    --max-design-review-rounds 4 --reviewer-model mistral/some-model \
    --enable-final-gate
assert_rc 0 "generator exits 0"
RUN_DIR="$FIXTURES/source.run"
if python3 -c "
import json, sys
p = json.load(open('$RUN_DIR/params.json'))
sys.exit(0 if p['max_design_review_rounds'] == 4
    and p['reviewer_model'] == 'mistral/some-model'
    and p['enable_final_gate'] is True
    and p['project_git_branch'] == 'feature/login' else 1)
"; then
    ok "params.json records the given parameters"
else
    fail "params.json records the given parameters"
fi
assert_out_grep 'PDD_MAX_DESIGN_REVIEW_ROUNDS' "prints the env table"
assert_out_grep 'mistral/some-model' "the env table shows the reviewer model"

# A stale autonomous-pdd run layout is cleaned on regeneration.
mkdir -p "$RUN_DIR/vibe"
printf 'stale\n' > "$RUN_DIR/env.txt"
run_in "$FIXTURES/source" python3 "$GEN_CONFIG" \
    --checkout-root "$FIXTURES/source" --project-git-branch feature/login
assert_rc 0 "regeneration exits 0"
if [[ ! -e "$RUN_DIR/env.txt" && ! -e "$RUN_DIR/vibe" ]]; then
    ok "stale run-layout artifacts are removed"
else
    fail "stale run-layout artifacts are removed"
fi

group "launcher: guards (docker stubbed)"

make_bin
make_home
stub_docker 1
run_split env HOME="$WORK_DIR/home" python3 "$LAUNCH" \
    --checkout-root "$FIXTURES/source" --project-git-branch feature/login
assert_rc 3 "missing image exits 3"
assert_err_grep 'setup\.py' "the error names the setup command"

stub_docker 0
run_split env HOME="$WORK_DIR/home" python3 "$LAUNCH" \
    --checkout-root "$FIXTURES/source" --project-git-branch feature/login \
    --max-design-review-rounds 9
assert_rc 2 "a drifted parameter set exits 2"
assert_err_grep 'generated with different parameters' \
    "the drift guard names the conflict"

run_split env HOME="$WORK_DIR/home" python3 "$LAUNCH" \
    --checkout-root "$FIXTURES/source" --project-git-branch feature/login \
    --project-git-repo "$FIXTURES/source" \
    --read-only-mount-paths "$FIXTURES/nonexistent"
assert_rc 2 "a missing read-only mount exits 2"

group "launcher: report (docker stubbed)"

# A launcher-only resume must not leave a pre-avoid-env-txt-file key copy
# lying beside the checkout: the stale-layout cleanup runs on launch too,
# not only on regeneration.
mkdir -p "$RUN_DIR/vibe"
printf 'stale-key\n' > "$RUN_DIR/env.txt"
run_in "$FIXTURES/source" python3 "$LAUNCH" \
    --checkout-root "$FIXTURES/source" --project-git-branch feature/login \
    --project-git-repo "$FIXTURES/source"
assert_rc 0 "launch exits 0"
if [[ ! -e "$RUN_DIR/env.txt" && ! -e "$RUN_DIR/vibe" ]]; then
    ok "the launcher removes a stale env.txt and sibling vibe/ tree"
else
    fail "the launcher removes a stale env.txt and sibling vibe/ tree"
fi
assert_out_grep 'Container: feature-login' "the report names the container"
assert_out_grep 'docker logs -f feature-login' "the report names the follow command"
assert_out_grep 'autonomous-pdd-spec-kit' \
    "the report names the workflow"
assert_out_grep '## PR summary' "the report names the PR summary section"
assert_out_grep 'push -u origin' "the report names the publish command"
if grep -q -- '--env MISTRAL_API_KEY' "$WORK_DIR/docker.log" && \
    ! grep -q 'fixture-raw-key' "$WORK_DIR/docker.log"; then
    ok "the key travels by name only, never in the docker argv"
else
    fail "the key travels by name only, never in the docker argv"
fi
if grep -q -- '--user' "$WORK_DIR/docker.log"; then
    ok "the container runs as the invoking host user"
else
    fail "the container runs as the invoking host user"
fi

run_in "$FIXTURES/source" python3 "$GEN_CONFIG" \
    --checkout-root "$FIXTURES/source" --project-git-branch feature/login \
    --coder-model some-vibe-model --coder-thinking high
assert_rc 0 "regeneration with the coder parameters exits 0"

run_in "$FIXTURES/source" python3 "$LAUNCH" \
    --checkout-root "$FIXTURES/source" --project-git-branch feature/login \
    --project-git-repo "$FIXTURES/source" --final-gate-verdict approve \
    --coder-model some-vibe-model --coder-thinking high
assert_rc 0 "launch with a gate verdict exits 0"
if grep -q 'PDD_FINAL_GATE_VERDICT=approve' "$WORK_DIR/docker.log"; then
    ok "--final-gate-verdict reaches the container environment"
else
    fail "--final-gate-verdict reaches the container environment"
fi
if grep -q 'PDD_VIBE_MODEL=some-vibe-model' "$WORK_DIR/docker.log" && \
    grep -q 'PDD_VIBE_THINKING=high' "$WORK_DIR/docker.log"; then
    ok "--coder-model and --coder-thinking reach the container environment"
else
    fail "--coder-model and --coder-thinking reach the container environment"
fi

group "build_image: guards"

# Without docker on PATH the build refuses before doing anything.
mkdir -p "$WORK_DIR/empty-bin"
ln -sf "$(command -v python3)" "$WORK_DIR/empty-bin/python3"
run_split env PATH="$WORK_DIR/empty-bin" python3 "$BUILD_IMAGE"
assert_rc 3 "missing docker exits 3"
assert_err_grep 'docker is required' "the error names docker"

: > "$WORK_DIR/docker.log"
stub_docker 1
run_split python3 "$BUILD_IMAGE"
assert_rc 3 "a missing base image exits 3"
assert_err_grep 'autonomous-pdd/scripts/setup\.py' \
    "the error names the sibling skill's setup command"

: > "$WORK_DIR/docker.log"
stub_docker 0
run_split python3 "$BUILD_IMAGE"
assert_rc 0 "the build exits 0"
if grep -q 'image inspect autonomous-pdd:latest' "$WORK_DIR/docker.log" && \
    grep -qE -- '-f .*autonomous-pdd-spec-kit/assets/Dockerfile' \
    "$WORK_DIR/docker.log" && \
    grep -q 'autonomous-pdd-spec-kit:v' "$WORK_DIR/docker.log" && \
    grep -q 'autonomous-pdd-spec-kit:latest' "$WORK_DIR/docker.log"; then
    ok "the build verifies the base image, uses the skill's Dockerfile, and tags both"
else
    fail "the build verifies the base image, uses the skill's Dockerfile, and tags both"
fi

group "entrypoint: prepare and resume (specify stubbed)"

ENTRY="$FIXTURES/entry-checkout"
new_repo "$ENTRY"
git -C "$ENTRY" checkout -q -b feature/login
TEMPLATE="$FIXTURES/template/.specify"
mkdir -p "$TEMPLATE"
printf 'template\n' > "$TEMPLATE/marker"
mkdir -p "$WORK_DIR/harness"
printf 'policy\n' > "$WORK_DIR/harness/vibe-config.toml"
printf '{"permission": "opencode-fixture"}\n' > "$WORK_DIR/harness/opencode.json"
stub_specify

run env PDD_CHECKOUT="$ENTRY" PDD_HARNESS_DIR="$WORK_DIR/harness" \
    PDD_SPECIFY_TEMPLATE="$TEMPLATE" \
    PDD_MAX_DESIGN_REVIEW_ROUNDS=4 PDD_REVIEWER_MODEL=mistral/some-model \
    PDD_VIBE_MODEL=some-vibe-model PDD_VIBE_THINKING=high \
    PDD_ENABLE_FINAL_GATE=true PDD_FINAL_GATE_VERDICT=approve \
    python3 "$RUN_WORKFLOW"
assert_rc 0 "a fresh start exits 0"
if [[ -f "$ENTRY/.specify/marker" ]]; then
    ok "the template .specify is copied into the checkout"
else
    fail "the template .specify is copied into the checkout"
fi
if grep -q 'policy' "$ENTRY/.vibe/config.toml" && \
    grep -q 'opencode' "$ENTRY/.opencode/opencode.json"; then
    ok "the harness configs land in the checkout"
else
    fail "the harness configs land in the checkout"
fi
for EXCLUDED in .specify/ .vibe/ .opencode/; do
    if grep -qF "$EXCLUDED" "$ENTRY/.git/info/exclude"; then
        ok "git exclude lists $EXCLUDED"
    else
        fail "git exclude lists $EXCLUDED"
    fi
done
if grep -q 'workflow run autonomous-pdd-spec-kit' "$WORK_DIR/specify.log" && \
    grep -q 'max_design_review_rounds=4' "$WORK_DIR/specify.log" && \
    grep -q 'enable_final_gate=true' "$WORK_DIR/specify.log" && \
    grep -q 'final_gate_verdict=approve' "$WORK_DIR/specify.log"; then
    ok "a fresh start runs the workflow with the env inputs, gate verdict included"
else
    fail "a fresh start runs the workflow with the env inputs, gate verdict included"
fi

# The coding steps' model and thinking level travel out of band, because
# the vibe adapter drops the workflow's per-step model setting: the
# entrypoint exports VIBE_ACTIVE_MODEL and appends --thinking through the
# adapter's extra-args channel.
if grep -q 'VIBE_ACTIVE_MODEL=some-vibe-model' "$WORK_DIR/specify.log" && \
    grep -q 'SPECKIT_INTEGRATION_VIBE_EXTRA_ARGS=--thinking high' \
    "$WORK_DIR/specify.log"; then
    ok "the entrypoint sets the Vibe model and thinking channels"
else
    fail "the entrypoint sets the Vibe model and thinking channels"
fi

# An unset gate verdict is not forwarded: an empty env keeps a paused gate
# waiting instead of approving it silently.
: > "$WORK_DIR/specify.log"
run env PDD_CHECKOUT="$ENTRY" PDD_HARNESS_DIR="$WORK_DIR/harness" \
    PDD_SPECIFY_TEMPLATE="$TEMPLATE" python3 "$RUN_WORKFLOW"
assert_rc 0 "a start without a gate verdict exits 0"
if grep -q 'final_gate_verdict=' "$WORK_DIR/specify.log"; then
    fail "an unset gate verdict is not forwarded"
else
    ok "an unset gate verdict is not forwarded"
fi
if grep -q 'VIBE_ACTIVE_MODEL=$' "$WORK_DIR/specify.log" && \
    grep -q 'SPECKIT_INTEGRATION_VIBE_EXTRA_ARGS=$' "$WORK_DIR/specify.log"; then
    ok "unset PDD_VIBE_* values leave the Vibe channels untouched"
else
    fail "unset PDD_VIBE_* values leave the Vibe channels untouched"
fi

# A resumed run whose status is PAUSED must resume, not start a new run.
printf 'fixture-run\n' > "$ENTRY/.specify/autonomous-pdd-spec-kit-run-id"
cat > "$BIN/specify" <<STUB
#!/usr/bin/env bash
printf '%s\n' "\$*" >> "$WORK_DIR/specify.log"
case "\$1 \$2 \$3" in
    "workflow status fixture-run") printf 'PAUSED\n' ; exit 0 ;;
    "workflow resume fixture-run") printf 'resumed\n' ; exit 0 ;;
    "workflow run"*) printf 'started\n' ; exit 0 ;;
    *) exit 0 ;;
esac
STUB
chmod +x "$BIN/specify"
: > "$WORK_DIR/specify.log"
run env PDD_CHECKOUT="$ENTRY" PDD_HARNESS_DIR="$WORK_DIR/harness" \
    PDD_SPECIFY_TEMPLATE="$TEMPLATE" python3 "$RUN_WORKFLOW"
assert_rc 0 "a resume attempt exits 0"
if grep -q 'workflow resume fixture-run' "$WORK_DIR/specify.log" && \
    ! grep -q 'workflow run autonomous-pdd-spec-kit' "$WORK_DIR/specify.log"; then
    ok "a paused saved run is resumed, not restarted"
else
    fail "a paused saved run is resumed, not restarted"
fi

# A completed saved run starts a new run instead.
cat > "$BIN/specify" <<STUB
#!/usr/bin/env bash
printf '%s\n' "\$*" >> "$WORK_DIR/specify.log"
case "\$1 \$2 \$3" in
    "workflow status fixture-run") printf 'COMPLETED\n' ; exit 0 ;;
    "workflow run"*) printf 'started\n' ; exit 0 ;;
    *) exit 0 ;;
esac
STUB
chmod +x "$BIN/specify"
: > "$WORK_DIR/specify.log"
run env PDD_CHECKOUT="$ENTRY" PDD_HARNESS_DIR="$WORK_DIR/harness" \
    PDD_SPECIFY_TEMPLATE="$TEMPLATE" python3 "$RUN_WORKFLOW"
assert_rc 0 "a restart after completion exits 0"
if grep -q 'workflow run autonomous-pdd-spec-kit' "$WORK_DIR/specify.log"; then
    ok "a completed saved run starts a new run"
else
    fail "a completed saved run starts a new run"
fi

group "setup: sibling guard and install"

INSTALL_ROOT="$FIXTURES/install/.agents/skills"
mkdir -p "$FIXTURES/install-nosibling"
run_split env HOME="$WORK_DIR/home" python3 "$SETUP" \
    "$FIXTURES/install-nosibling"
assert_rc 3 "a missing sibling skill exits 3"
assert_err_grep 'autonomous-pdd' "the error names the sibling skill"

SIBLING_ROOT="$FIXTURES/install/.agents/skills"
mkdir -p "$SIBLING_ROOT/autonomous-pdd/scripts"
printf '#!/usr/bin/env python3\n' > "$SIBLING_ROOT/autonomous-pdd/scripts/create_project.py"
: > "$WORK_DIR/docker.log"
run env HOME="$WORK_DIR/home" python3 "$SETUP" "$FIXTURES/install"
if [[ -f "$INSTALL_ROOT/autonomous-pdd-spec-kit/SKILL.md" && \
    -f "$INSTALL_ROOT/autonomous-pdd-spec-kit/workflow/workflow.yml" ]]; then
    ok "setup installs the skill tree"
else
    fail "setup installs the skill tree"
fi
if grep -q -- '-f .*autonomous-pdd-spec-kit/assets/Dockerfile' \
    "$WORK_DIR/docker.log" 2>/dev/null; then
    ok "setup builds the image"
else
    fail "setup builds the image"
fi

group "Dockerfile: layers"

run grep -q '^FROM autonomous-pdd:latest$' "$DOCKERFILE"
assert_rc 0 "the image builds FROM the autonomous-pdd base image"
run grep -q '^ARG SPECIFY_CLI_VERSION=' "$DOCKERFILE"
assert_rc 0 "the specify-cli pin is an ARG"
for COPY_TARGET in "autonomous-pdd-spec-kit/workflow" \
    "autonomous-pdd-spec-kit/personas" \
    "autonomous-pdd-spec-kit/scripts/run_workflow.py" \
    "autonomous-pdd-spec-kit/assets/vibe-config.toml" \
    "autonomous-pdd-spec-kit/assets/opencode.json"; do
    if grep -qF "COPY $COPY_TARGET" "$DOCKERFILE"; then
        ok "the Dockerfile COPYs $COPY_TARGET"
    else
        fail "the Dockerfile COPYs $COPY_TARGET"
    fi
done
run grep -q 'specify init /opt/specify-template --integration vibe' "$DOCKERFILE"
assert_rc 0 "the template project is initialized with the vibe integration"
run grep -q -- '--configure-ignore-file' "$DOCKERFILE"
assert_rc 0 "the opencode integration fixes the hidden .specify glob paths"
run grep -q 'specify workflow add /opt/workflow --dev' "$DOCKERFILE"
assert_rc 0 "the workflow is installed from the baked package, not a catalog"
run grep -q 'ENTRYPOINT \["python3", "/opt/skills/run_workflow.py"\]' "$DOCKERFILE"
assert_rc 0 "the entrypoint is the baked run_workflow.py"

group "skill validation"

if [[ -x "$VALIDATOR" ]] || [[ -f "$VALIDATOR" ]]; then
    run python3 "$VALIDATOR" "$SKILL_DIR"
    assert_rc 0 "SKILL.md validates against the Agent Skills specification"
else
    ok "the agent-sop-author validator is absent; skipped"
fi

finish
