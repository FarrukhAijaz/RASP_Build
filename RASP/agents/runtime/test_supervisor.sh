#!/usr/bin/env bash
set -euo pipefail
repo=$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)
scratch="$repo/agents/runtime/.test-fixtures/supervisor-$$"
mkdir -p "$scratch"
trap 'rm -rf -- "$scratch"' EXIT
fixture="$scratch/project"
mkdir -p "$fixture/agents/runtime" "$fixture/reports" "$fixture/pipeline/stage0_project_initialization"
cp "$repo/agents/runtime/supervise.sh" "$repo/agents/runtime/filter-plugin-warnings.mjs" "$repo/agents/runtime/plugin-warning-policy.json" "$fixture/agents/runtime/"
cp "$repo/agents/stage_contracts.json" "$fixture/agents/"
printf '%% fixture\n' > "$fixture/pipeline/stage0_project_initialization/validate_stage0.m"
printf '## Overall Status: PASSED\n' > "$fixture/reports/stage0_initial_project_report.md"
printf 'approved\n' > "$fixture/approved.txt"
git -C "$fixture" init -q
# Reuse existing local Git provenance without creating commits or fetching a remote.
git -C "$fixture" fetch --quiet --no-tags "$repo" HEAD
git -C "$fixture" reset --quiet --mixed FETCH_HEAD
cat > "$scratch/fake-matlab" <<'RUNNER'
#!/usr/bin/env bash
set -euo pipefail
[[ "$GIT_PAGER" == cat && "$PAGER" == cat ]]
printf 'Warning: Failed to register requirement link type "codebeamer_rmi".\nError message: Unable to resolve the name '\''linktypes.codebeamer_rmi'\''.\nWarning: Model codebeamer_input has an unmapped port.\n'
case "$FAKE_BEHAVIOR" in
    pass) printf '## Overall Status: PASSED\n' > reports/stage0_initial_project_report.md ;;
    stale) test ! -e reports/stage0_initial_project_report.md ;;
    fail) printf 'changed\n' > approved.txt; printf 'Error: model initialization failed.\n'; exit 7 ;;
    gate-fail) printf '## Overall Status: FAILED\n' > reports/stage0_initial_project_report.md ;;
    retry)
        if [[ ! -e "$FAKE_MARKER" ]]; then touch "$FAKE_MARKER"; printf 'changed\n' > approved.txt; exit 7; fi
        test "$(cat approved.txt)" = approved
        printf '## Overall Status: PASSED\n' > reports/stage0_initial_project_report.md ;;
esac
RUNNER
chmod +x "$scratch/fake-matlab"
export RASP_AGENT_RUNS_DIR="$scratch/runs" RASP_MATLAB_BIN="$scratch/fake-matlab" FAKE_MARKER="$scratch/marker"
run() { bash "$fixture/agents/runtime/supervise.sh" "$@"; }
expect_fail() { if "$@" > "$scratch/last-output" 2>&1; then echo 'Expected failure' >&2; exit 1; fi; }
export FAKE_BEHAVIOR=pass
run plan PLAN 00 00 > "$scratch/plan"
jq -e '.id==0' "$scratch/plan" >/dev/null
run run PASS 0 0
! grep -q 'Failed to register requirement link type\|Unable to resolve the name' "$scratch/runs/PASS/stage-0-attempt-0.log"
grep -q 'Warning: Model codebeamer_input has an unmapped port.' "$scratch/runs/PASS/stage-0-attempt-0.log"
run resume PASS
# Simulate interruption after the before-stage checkpoint was saved.
tar -C "$scratch/runs/PASS/workspace" --exclude=./.git -cf "$scratch/runs/PASS/stage-0-before.tar" .
printf '0\n' > "$scratch/runs/PASS/active-stage"
printf 'interrupted\n' > "$scratch/runs/PASS/workspace/approved.txt"
run resume PASS
[[ ! -e "$scratch/runs/PASS/active-stage" ]]
cmp "$fixture/approved.txt" "$scratch/runs/PASS/workspace/approved.txt"
jq -e '.status=="COMPLETED"' "$scratch/runs/PASS/status.json" >/dev/null
printf 'tampered\n' >> "$scratch/runs/PASS/workspace/approved.txt"
expect_fail run resume PASS
export FAKE_BEHAVIOR=stale
expect_fail run run STALE 0 0
jq -e '.status=="FAILED" and .rollback==true' "$scratch/runs/STALE/stage-0-result.json" >/dev/null
export FAKE_BEHAVIOR=gate-fail
expect_fail run run GATEFAIL 0 0
export FAKE_BEHAVIOR=fail
expect_fail run run FAIL 0 0
grep -q 'Error: model initialization failed.' "$scratch/runs/FAIL/stage-0-attempt-0.log"
jq -e '.exitCode==7' "$scratch/runs/FAIL/stage-0-result.json" >/dev/null
cmp "$fixture/approved.txt" "$scratch/runs/FAIL/workspace/approved.txt"
expect_fail run resume FAIL
jq -e '.status=="BLOCKED"' "$scratch/runs/FAIL/status.json" >/dev/null
export FAKE_BEHAVIOR=retry RASP_AGENT_RETRIES=1
run run RETRY 0 0
jq -e '.attempt==1 and .status=="PASSED"' "$scratch/runs/RETRY/stage-0-result.json" >/dev/null
export FAKE_BEHAVIOR=fail
expect_fail run run CAP 0 0
[[ $(find "$scratch/runs/CAP" -name 'stage-0-attempt-*.log' | wc -l) == 2 ]]
expect_fail run resume CAP
export RASP_AGENT_RETRIES=2
expect_fail run run INVALID 0 0
[[ ! -d "$scratch/runs/INVALID" ]]
export RASP_AGENT_RETRIES=0
mkdir -p "$scratch/runs/LOCK"
exec 8>"$scratch/runs/LOCK/lock"; flock -n 8
expect_fail run run LOCK 0 0
flock -u 8
expect_fail run run '../BAD' 0 0
expect_fail run run MISSING 1 1
printf 'Supervisor tests passed: plan, success, resume, hash mismatch, stale gate, failed gate, rollback, bounded retry, retry exhaustion, lock, invalid request, predecessor block.\n'
