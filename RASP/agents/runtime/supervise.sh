#!/usr/bin/env bash
# Deterministic stage supervisor. All stage mutations stay in an isolated run workspace.
set -euo pipefail
export LC_ALL=C
export GIT_PAGER=cat PAGER=cat
source_repo=$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)
contracts="$source_repo/agents/stage_contracts.json"
usage() { echo 'Usage: bash agents/runtime/supervise.sh plan|run|resume RUN_ID [START_STAGE END_STAGE]'; }
[[ $# -ge 2 ]] || { usage; exit 2; }
mode=$1; run_id=$2; start=${3:-0}; end=${4:-13}
[[ "$mode" == plan || "$mode" == run || "$mode" == resume ]] || { usage; exit 2; }
[[ "$run_id" =~ ^[A-Za-z0-9_-]+$ && "$start" =~ ^[0-9]+$ && "$end" =~ ^[0-9]+$ ]] || exit 2
[[ ${#run_id} -le 80 && ${#start} -le 2 && ${#end} -le 2 ]] || exit 2
start=$((10#$start)); end=$((10#$end))
(( start <= end && end <= 13 )) || exit 2
retries=${RASP_AGENT_RETRIES:-0}
[[ "$retries" =~ ^[01]$ ]] || { echo 'Retries must be 0 or 1; no automatic corrections are approved.' >&2; exit 2; }
backend=${RASP_MATLAB_BACKEND:-batch}
session_id=${RASP_MCP_SESSION_ID:-}
[[ "$backend" == batch || "$backend" == mcp ]] || { echo 'RASP_MATLAB_BACKEND must be batch or mcp.' >&2; exit 2; }
if [[ "$backend" == mcp && "$mode" == run ]]; then
    [[ "$session_id" =~ ^[A-Za-z0-9_-]{1,80}$ ]] || { echo 'MCP requires an externally provisioned dedicated RASP_MCP_SESSION_ID.' >&2; exit 2; }
fi
# MCP is externally serviced by generic evaluate_matlab_code, never terminal MATLAB.
transport="$source_repo/agents/runtime/mcp-transport.mjs"
root=${RASP_AGENT_RUNS_DIR:-$(dirname "$source_repo")/RASP_agent_runs}
mkdir -p "$root"; root=$(cd "$root" && pwd)
[[ "$root/" != "$source_repo/"* ]] || { echo 'Run root must be outside the project.' >&2; exit 2; }
run_dir="$root/$run_id"; workspace="$run_dir/workspace"
if [[ "$mode" == plan ]]; then
    jq --argjson start "$start" --argjson finish "$end" '.stages[] | select(.id >= $start and .id <= $finish) | {id,agent,entrypoint,gate,gateKind}' "$contracts"
    exit 0
fi
mkdir -p "$run_dir"
exec 9>"$run_dir/lock"
flock -n 9 || { echo 'This run is already active.' >&2; exit 1; }

write_json() { local dest=$1; shift; jq "$@" > "$dest.tmp"; mv "$dest.tmp" "$dest"; }
gate_valid() {
    local stage=$1 gate kind
    gate=$(jq -r --argjson id "$stage" '.stages[]|select(.id==$id)|.gate' "$contracts")
    kind=$(jq -r --argjson id "$stage" '.stages[]|select(.id==$id)|.gateKind' "$contracts")
    [[ -s "$workspace/$gate" ]] || return 1
    if [[ "$kind" == report ]]; then
        grep -q '^## Overall Status: PASSED' "$workspace/$gate"
    else
        jq -e '(.status=="PASSED" or .status=="WARNING") and ((.errors // [])|length==0)' "$workspace/$gate" >/dev/null || return 1
        case "$stage" in
            5) jq -e '.metrics.untraced==0 and .metrics.brokenLinks==0 and .metrics.missingLinks==0 and .metrics.orphanLinks==0' "$workspace/$gate" >/dev/null ;;
            7) jq -e '.metrics.failedChecks==0' "$workspace/$gate" >/dev/null ;;
            10) jq -e '.metrics.scope=="ALL" and .metrics.passed==.metrics.testsTotal and .metrics.failed==0 and .metrics.requirementsVerified==.metrics.requirements' "$workspace/$gate" >/dev/null ;;
            11) jq -e '.metrics.errors==0' "$workspace/$gate" >/dev/null ;;
            12) jq -e '.metrics.scope=="ALL" and .metrics.passed==.metrics.testsTotal and .metrics.failed==0 and .metrics.requirementsVerified==.metrics.requirements and .metrics.signalsDifferent==0 and .metrics.cyclesCompared>0' "$workspace/$gate" >/dev/null ;;
            13) jq -e '.metrics.checksumsVerified==true and .metrics.published==true' "$workspace/$gate" >/dev/null ;;
        esac
    fi
}
workspace_hashes() {
    (cd "$workspace"; find . -type f -not -path './.git/*' -not -path './slprj/*' -not -name '*.slxc' -print0 | sort -z | xargs -0 sha256sum)
}
workspace_modes() {
    (cd "$workspace"; find . -not -path './.git/*' -not -path './slprj/*' -not -name '*.slxc' -printf '%m %y %p %l\0' | sort -z)
}
state() {
    write_json "$run_dir/status.json" -n --arg run "$run_id" --arg status "$1" --argjson stage "$2" --arg reason "$3" --arg workspace "$workspace" \
        '{schemaVersion:"1.0.0",runId:$run,status:$status,stage:$stage,reason:$reason,workspace:$workspace}'
}
if [[ "$mode" == run ]]; then
    [[ ! -e "$workspace" && ! -e "$run_dir/request.json" ]] || { echo 'Run exists; use resume or a new RUN_ID.' >&2; exit 1; }
    state PREPARING "$start" 'Creating isolated local snapshot'
    write_json "$run_dir/request.json" -n --arg run "$run_id" --argjson start "$start" --argjson finish "$end" --argjson retries "$retries" --arg backend "$backend" --arg session "$session_id" '{schemaVersion:"1.0.0",runId:$run,startStage:$start,endStage:$finish,retries:$retries,backend:$backend} + (if $backend=="mcp" then {sessionId:$session} else {} end)'
    binding_file=${RASP_AGENT_BINDING_FILE:-}
    binding_tool="$source_repo/orchestration/source-binding.mjs"
    if [[ -n "$binding_file" ]]; then
        [[ "$retries" == 0 ]] || { state BLOCKED "$start" 'Bound execution does not allow automatic retries'; exit 1; }
        node "$binding_tool" seal "$binding_file" "$run_dir" "$start" "$end" || { state BLOCKED "$start" 'Invalid approved execution binding'; exit 1; }
    fi
    # No remote fetch and no LFS download: the overlay supplies actual local LFS bytes.
    GIT_LFS_SKIP_SMUDGE=1 git clone --quiet --no-hardlinks "$source_repo" "$workspace"
    (cd "$source_repo"; git ls-files --cached --others --exclude-standard -z | while IFS= read -r -d '' path; do if [[ -e "$path" || -L "$path" ]]; then printf '%s\0' "$path"; fi; done) > "$run_dir/source-files.bin"
    # Mirror tracked deletions as well as additions and modifications.
    (cd "$source_repo"; git ls-files --deleted -z) | (cd "$workspace"; xargs -0 -r rm -f --)
    (cd "$source_repo"; tar --null -T "$run_dir/source-files.bin" -cf -) | (cd "$workspace"; tar -xf -)
    if [[ -n "$binding_file" ]]; then
        jq -j '.sourceSnapshot.entries[] | select(.status=="deleted") | .path,"\u0000"' "$run_dir/execution-binding.json" | (cd "$workspace"; xargs -0 -r rm -f --)
        node "$binding_tool" verify "$workspace" "$run_dir/execution-binding.json" || { state BLOCKED "$start" 'Copied snapshot differs from approved inputs; no stage executed'; exit 1; }
    fi
    cp "$workspace/agents/stage_contracts.json" "$run_dir/stage_contracts.json"
    contracts="$run_dir/stage_contracts.json"
    git -C "$workspace" rev-parse HEAD > "$run_dir/source-head.txt"
    workspace_hashes > "$run_dir/source-checksums.txt"
    if [[ -n "$binding_file" ]]; then
        node "$binding_tool" baseline "$workspace" "$run_dir" > "$run_dir/binding-metadata.json" || { state BLOCKED "$start" 'Approved baseline provisioning failed'; exit 1; }
        write_json "$run_dir/request.json" --slurpfile binding "$run_dir/binding-metadata.json" '. + {executionBinding:$binding[0]}' "$run_dir/request.json"
    fi
    sha256sum "$contracts" "$run_dir/request.json" > "$run_dir/contracts.sha256"
    if [[ -n "$binding_file" ]]; then
        sha256sum "$run_dir/execution-binding.json" "$run_dir/binding-metadata.json" >> "$run_dir/contracts.sha256"
        if [[ -f "$run_dir/impact-baseline.json" ]]; then sha256sum "$run_dir/impact-baseline.json" >> "$run_dir/contracts.sha256"; fi
    fi
    # Partial runs explicitly import existing predecessor evidence; record its immutable hashes.
    : > "$run_dir/imported-gates.sha256"
    for ((i=0;i<start;i++)); do
        gate_valid "$i" || { state BLOCKED "$i" 'Imported predecessor gate is missing or failed'; exit 1; }
        gate=$(jq -r --argjson id "$i" '.stages[]|select(.id==$id)|.gate' "$contracts")
        (cd "$workspace"; sha256sum "$gate") >> "$run_dir/imported-gates.sha256"
    done
    workspace_hashes > "$run_dir/checkpoint-checksums.txt"
    if [[ -n "$binding_file" ]]; then workspace_modes > "$run_dir/checkpoint-modes.bin"; fi
else
    [[ -f "$run_dir/request.json" && -d "$workspace" ]] || { echo 'No resumable run.' >&2; exit 1; }
    contracts="$run_dir/stage_contracts.json"
    sha256sum -c "$run_dir/contracts.sha256" >/dev/null || { echo 'Contracts changed; resume blocked.' >&2; exit 1; }
    [[ "$(git -C "$workspace" rev-parse HEAD)" == "$(cat "$run_dir/source-head.txt")" ]] || { echo 'Workspace Git HEAD changed; resume blocked.' >&2; exit 1; }
    start=$(jq -r '.startStage' "$run_dir/request.json")
    end=$(jq -r '.endStage' "$run_dir/request.json")
    retries=$(jq -r '.retries' "$run_dir/request.json")
    [[ "$start" =~ ^[0-9]+$ && "$end" =~ ^[0-9]+$ && "$retries" =~ ^[01]$ ]] && (( start <= end && end <= 13 )) || exit 2
    [[ -f "$run_dir/checkpoint-checksums.txt" ]] || { echo 'Incomplete preparation; create a new run.' >&2; exit 1; }
    backend=$(jq -r '.backend // "batch"' "$run_dir/request.json")
    session_id=$(jq -r '.sessionId // ""' "$run_dir/request.json")
    # A possibly live MATLAB call must never be rolled back or resumed.
    if [[ -f "$run_dir/active-mcp.json" ]]; then
        [[ -f "$run_dir/active-stage" ]] || { state UNCERTAIN "$start" 'MCP active-stage checkpoint missing; recovery blocked'; exit 1; }
        node "$transport" recover "$run_dir" > "$run_dir/mcp-recovery.json" || { state UNCERTAIN "$(cat "$run_dir/active-stage")" 'MCP completion unverified; no rollback, retry or resume allowed'; exit 1; }
        rm "$run_dir/active-mcp.json"
    fi
    # Interrupted jobs with a verified stopped backend restore their before-state snapshot.
    if [[ -f "$run_dir/active-stage" ]]; then
        stage=$(cat "$run_dir/active-stage")
        [[ -f "$run_dir/stage-$stage-before.tar" ]] || exit 1
        find "$workspace" -mindepth 1 -maxdepth 1 ! -name .git -exec rm -rf -- {} +
        tar -xf "$run_dir/stage-$stage-before.tar" -C "$workspace"
        rm "$run_dir/active-stage"
        rm -f -- "$run_dir/stage-$stage-result.json" "$run_dir/impact-stage-$stage-prepared.json"
        if (( stage <= 3 )); then rm -f -- "$run_dir/fresh-impact-provenance.json" "$run_dir/fresh-impact.sha256"; fi
    fi
    if [[ -f "$run_dir/fresh-impact.sha256" ]]; then sha256sum -c "$run_dir/fresh-impact.sha256" >/dev/null || { state BLOCKED "$start" 'Fresh impact provenance changed'; exit 1; }; fi
    if [[ -f "$run_dir/execution-binding.json" ]]; then
        workspace_modes > "$run_dir/current-modes.bin"
        cmp "$run_dir/checkpoint-modes.bin" "$run_dir/current-modes.bin" || { state BLOCKED "$start" 'Bound workspace modes or links changed since checkpoint'; exit 1; }
    fi
    workspace_hashes > "$run_dir/current-checksums.txt"
    cmp "$run_dir/checkpoint-checksums.txt" "$run_dir/current-checksums.txt" || { state BLOCKED "$start" 'Workspace changed since checkpoint'; exit 1; }
fi

# An interrupted MCP request remains durably active even if this shell is killed.
trap 'if [[ -f "$run_dir/active-mcp.json" ]]; then state UNCERTAIN "${stage:-$start}" "Supervisor interrupted; completion receipt required before recovery"; fi' EXIT
matlab_bin=${RASP_MATLAB_BIN:-/usr/local/MATLAB/R2024b/bin/matlab}
for ((stage=start;stage<=end;stage++)); do
    if [[ -f "$run_dir/stage-$stage-result.json" ]] && jq -e '.status=="PASSED" or .status=="WARNING"' "$run_dir/stage-$stage-result.json" >/dev/null; then
        gate_valid "$stage" || { state BLOCKED "$stage" 'Completed stage gate rejected'; exit 1; }
        completed_gate=$(jq -r --argjson id "$stage" '.stages[]|select(.id==$id)|.gate' "$contracts")
        [[ "$(sha256sum "$workspace/$completed_gate" | cut -d ' ' -f1)" == "$(jq -r '.gateSha256' "$run_dir/stage-$stage-result.json")" ]] || { state BLOCKED "$stage" 'Completed stage gate hash changed'; exit 1; }
        continue
    fi
    for ((i=0;i<stage;i++)); do gate_valid "$i" || { state BLOCKED "$stage" "Predecessor $i failed"; exit 1; }; done
    entry=$(jq -r --argjson id "$stage" '.stages[]|select(.id==$id)|.entrypoint' "$contracts")
    gate=$(jq -r --argjson id "$stage" '.stages[]|select(.id==$id)|.gate' "$contracts")
    kind=$(jq -r --argjson id "$stage" '.stages[]|select(.id==$id)|.kind' "$contracts")
    if [[ -f "$run_dir/stage-$stage-result.json" ]] && jq -e '.status=="FAILED"' "$run_dir/stage-$stage-result.json" >/dev/null; then
        state BLOCKED "$stage" 'Failed stage exhausted its bounded attempts; review and start a new run'
        exit 1
    fi
    tar -C "$workspace" --exclude=./.git -cf "$run_dir/stage-$stage-before.tar" .
    printf '%s\n' "$stage" > "$run_dir/active-stage"
    accepted=false
    for ((attempt=0;attempt<=retries;attempt++)); do
        state RUNNING "$stage" "Attempt $attempt"
        # A pre-existing success artifact cannot certify a new execution.
        rm -f -- "$workspace/$gate"
        if [[ -f "$run_dir/binding-metadata.json" ]] && jq -e '.comparisonBaselineAvailable==true' "$run_dir/binding-metadata.json" >/dev/null && (( stage == 1 || stage == 3 )); then
            node "$source_repo/orchestration/fresh-impact.mjs" prepare "$workspace" "$run_dir" "$stage" || { state BLOCKED "$stage" 'Fresh impact output preparation failed'; exit 1; }
        fi
        log="$run_dir/stage-$stage-attempt-$attempt.log"
        echo "Running stage $stage ($entry); log: $log"
        rc=0
        if [[ "$kind" == matlab && "$backend" == mcp ]]; then
            node "$transport" serve "$run_dir" "$stage" "$attempt" "$session_id" "$$" > "$log" 2>&1 || rc=$?
            if (( rc == 125 )) || [[ ! -f "$run_dir/active-mcp.json" ]]; then
                state UNCERTAIN "$stage" 'MCP execution not proven stopped; preserve workspace and before-state snapshot'
                echo "UNCERTAIN: $log; no rollback, retry or resume without a verified receipt." >&2
                exit 1
            fi
            node "$transport" recover "$run_dir" > "$run_dir/mcp-completion.json" || { state UNCERTAIN "$stage" 'MCP receipt verification failed; preserve workspace'; exit 1; }
            mcp_request=$(jq -r '.requestFile' "$run_dir/active-mcp.json")
            mcp_diary="$(dirname "$mcp_request")/matlab.log"
            if [[ -f "$mcp_diary" ]]; then
                node "$workspace/agents/runtime/filter-plugin-warnings.mjs" < "$mcp_diary" >> "$log"
            fi
            rm "$run_dir/active-mcp.json"
        elif [[ "$kind" == matlab ]]; then
            (cd "$workspace"; RASP_RUN_ID="$run_id" RASP_MIL_SCOPE=ALL timeout --signal=TERM --kill-after=30s 1800 "$matlab_bin" -batch "disp('RASP_STAGE_ENTER'); run('$entry'); disp('RASP_STAGE_EXIT')") 2>&1 | node "$workspace/agents/runtime/filter-plugin-warnings.mjs" > "$log" || rc=$?
        else
            (cd "$workspace"; RASP_RUN_ID="$run_id" RASP_ARTIFACT_DIR="$run_dir/publication" timeout --signal=TERM --kill-after=30s 1800 bash "$entry") > "$log" 2>&1 || rc=$?
        fi
        if (( rc == 0 )) && gate_valid "$stage"; then
            accepted=true
            status=PASSED
            if [[ "$stage" -ge 4 ]]; then status=$(jq -r '.status' "$workspace/$gate"); fi
            hash=$(sha256sum "$workspace/$gate" | cut -d ' ' -f1)
            write_json "$run_dir/stage-$stage-result.json" -n --argjson stage "$stage" --arg status "$status" --arg gate "$gate" --arg hash "$hash" --arg log "$log" --argjson attempt "$attempt" \
                '{schemaVersion:"1.0.0",stage:$stage,status:$status,gate:$gate,gateSha256:$hash,log:$log,attempt:$attempt,correctionsApplied:[],rollback:false}'
            if [[ -f "$run_dir/execution-binding.json" ]]; then
                if (( stage == 3 )) && jq -e '.comparisonBaselineAvailable==true' "$run_dir/binding-metadata.json" >/dev/null; then
                    node "$source_repo/orchestration/fresh-impact.mjs" capture "$workspace" "$run_dir" || { state BLOCKED "$stage" 'Fresh impact capture unavailable; no verified analysis claim'; exit 1; }
                    sha256sum "$run_dir/fresh-impact-provenance.json" > "$run_dir/fresh-impact.sha256"
                fi
                workspace_modes > "$run_dir/checkpoint-modes.bin"
            fi
            workspace_hashes > "$run_dir/checkpoint-checksums.txt"
            break
        fi
        # Preserve failed evidence outside the workspace before exact rollback.
        if [[ -f "$workspace/$gate" ]]; then cp "$workspace/$gate" "$run_dir/stage-$stage-attempt-$attempt-failed-gate"; fi
        find "$workspace" -mindepth 1 -maxdepth 1 ! -name .git -exec rm -rf -- {} +
        tar -xf "$run_dir/stage-$stage-before.tar" -C "$workspace"
        write_json "$run_dir/stage-$stage-result.json" -n --argjson stage "$stage" --arg log "$log" --argjson rc "$rc" --argjson attempt "$attempt" \
            '{schemaVersion:"1.0.0",stage:$stage,status:"FAILED",log:$log,exitCode:$rc,attempt:$attempt,correctionsApplied:[],rollback:true,reason:"Process failed or fresh output gate rejected; no functional correction attempted."}'
    done
    rm "$run_dir/active-stage"
    if [[ "$accepted" != true ]]; then state FAILED "$stage" 'Stage failed; workspace rolled back, human review required'; exit 1; fi
    rm "$run_dir/stage-$stage-before.tar"
done
state COMPLETED "$end" 'Selected stages completed; results remain in isolated workspace'
echo "Completed: $run_dir/status.json"
