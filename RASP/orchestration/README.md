# Local interactive orchestration (Section 7 prototype)

This optional, dependency-free Node.js 18+ application wraps the existing [deterministic supervisor](../agents/runtime/supervise.sh). It does not invoke AI specialists or replace MATLAB stage logic. Start with the [RASP installation/operator guide](../agents/README.md): this local development checkout contains untracked orchestration/runtime additions, so a clean clone is not yet a complete runnable delivery. Confirm all required files and engineering prerequisites before using the commands below.

No npm dependency installation is needed; Node.js/npm, the supervisor's host tools, and MATLAB/products/licenses for actual stages are still prerequisites. SATK and generic MATLAB MCP are not dashboard prerequisites. The VS Code RASP-agent/MCP workflow is separate; this dashboard currently launches deterministic batch jobs, not MCP stages. Local hosting does not mean hosted AI inference is offline.

```bash
npm --prefix orchestration test
npm --prefix orchestration start
```

Open **http://127.0.0.1:8787** (use this exact address, not `localhost`). `RASP_DASHBOARD_PORT` can select another unprivileged port. No packages need installing. The server binds only to loopback; do not expose it through a proxy, tunnel or public interface. Remote authentication, multi-user access, database/queue integration, n8n and production deployment are not implemented.

## Interface

The responsive dark workspace uses a sidebar, live summary cards, scope-aware stage tiles, accessible progress indicators and a terminal-style log viewer. Native CSS layers, Grid, custom properties and responsive breakpoints provide the design without remote assets or additional dependencies. Partial runs explicitly mark stages outside their range rather than implying they failed or remain pending. Browser checks cover desktop and 390-pixel mobile layouts, summary accuracy, plan validation and log viewing; reduced-motion and visible keyboard-focus styles are included.

## Workflow

1. Select a run ID and stage range, then preview the versioned stage/owner plan.
2. Explicitly confirm execution. A new isolated snapshot is created by the supervisor, with no automatic retries or functional corrections.
3. View the stage timeline, worker outcome, supervisor outcome and bounded log tails. Status refreshes every four seconds.
4. Existing runs—including `AGENT-FULL-20261020-03`—are listed from the sibling `RASP_agent_runs` directory. No job is launched merely by viewing a run.
5. Resume an eligible checkpoint explicitly. The original supervisor verifies hashes and rejects exhausted failures; FAILED/BLOCKED/PREPARING runs require review and a new run ID.

A worker exit of zero and a supervisor stage WARNING are separate concepts. Review the original reports in each isolated workspace before approving promotion. The UI never copies outputs over approved project files or publishes remotely.

## Controlled API

- `GET /api/plan`: stage contracts (read-only, no subprocess).
- `GET /api/runs`: existing runs and persisted worker metadata.
- `GET /api/runs/RUN_ID`: supervisor status, request, stage results and dashboard worker state.
- `GET /api/runs/RUN_ID/log?stage=0&attempt=0`: last 64 KiB of the selected stage log; omitting stage selects the dashboard worker log.
- `GET /api/runs/RUN_ID/stages/12`: native gate, metrics, warnings/errors, attempt, SHA-256, review and bounded evidence inventory. Missing execution timestamps are explicitly not recorded; inherited gates do not imply the stage was executed.
- `GET /api/runs/RUN_ID/evidence?file=...`: attachment-only download from that inventory. Reports use exact stage prefixes; gate-declared artifacts may come from workspace reports, stage artifacts or test results. Stage 13 also lists publication archives/checksums. Intermediate symlinks and traversal are rejected; HTML is downloaded, never rendered inline.
- `POST /api/reviews`: JSON `{ "runId": "WEB-001", "stage": 12, "gateSha256": "hash shown in evidence", "reviewer": "operator-id", "note": "Warning disposition" }`. Only unchanged executed WARNING gates are eligible. Reviewer identifiers are limited to 80 characters and notes to 1,000. Use non-personal operator/team identifiers.
- `GET /api/session`: process-session mutation token.
- `POST /api/jobs`: JSON `{ "mode": "run", "runId": "WEB-001", "startStage": 0, "endStage": 13 }`, or `{ "mode": "resume", "runId": "WEB-001" }`.

Mutations require exact same-origin `Origin`, `Content-Type: application/json` and `X-Rasp-Token` obtained from the local session. Host validation rejects DNS-rebinding hosts; there is no CORS access. Requests cannot choose an executable, arbitrary MATLAB expression, filesystem path or environment variable. Run IDs/ranges are validated, request bodies are limited to 4 KiB, metadata reads to 1 MiB, and symlink paths are rejected. This is a local trusted-operator prototype, not an OS sandbox or a guarantee against a malicious local user modifying files concurrently.

## Common stage output (Section 9)

The dependency-free [adapter](stage-output.mjs) adds `output` to each stage-detail response. `GET /api/runs/RUN_ID/outputs` returns all fourteen common outputs in stage order. The [schema](../agents/schemas/stage-output.schema.json) is separate from the existing supervisor execution-result schema; no native runner or gate contract changes.

Every newly adapted output includes `runId`, canonical `stage`, numeric `stageId`, `status`, `errors`, `warnings`, `information`, `limitations`, safe discovered `artifacts`, native `metrics` and `nextStage` (null after Stage 13). The schema accepts the additive information/limitations arrays without requiring them in historical records. Information describes operating policies; limitations describe host/production delivery boundaries. Neither changes severity or means a warning was accepted. Additional execution/evidence fields preserve attempts, rollback and hash integrity. Missing timestamps remain null. `nextStage` is informational, never permission to execute.

Stages 0–3 derive their native decision from the exact report heading, with empty metrics/warning arrays rather than invented values. JSON stages preserve native metrics and warning/error strings only when the executed result matches the gate decision and SHA-256. An inherited or missing result is `NOT_EXECUTED`, even if the workspace contains a passing historical gate. Changed/missing/contradictory evidence is `INVALID_EVIDENCE`, never accepted. A failed supervisor result remains `FAILED` after rollback, even if a restored gate passes. Raw native evidence remains visible alongside the common output in the dashboard. Information/limitations follow the same integrity boundary and are empty for unverified or historical evidence lacking these fields. The evidence panel shows separate actionable-warning, operating-information and delivery-limitation counts, with full text below; historical native decisions are not reclassified.

Verification: all seven focused adapter cases pass, including accepted JSON/report outputs, inherited and missing gates, hash mismatch, contradictory decisions and failed-execution rollback. The completed pilot exposes fourteen VERIFIED outputs (five PASSED, nine WARNING); SIL retains 27/27 passing tests and zero differing signals. Browser validation confirms normalized Stage 12 metrics and Stage 0 report evidence remain visible.

Outputs are derived read-only views, not new authoritative gate files or approvals. Change detection and execution binding are separate contracts below; selective impacted-stage scheduling, uniform native runner inputs and automatic correction remain unimplemented.

## Requirements change planner (Section 10 foundation)

The dashboard compares the configured `requirementsSources.primary` text file with the selected run's isolated snapshot on refresh (four-second polling) or explicit Check. `GET /api/runs/RUN_ID/change-plan?release=false` exposes the same read-only plan; `release=true` requires full regression even when source bytes match. SHA-256 compares exact bytes, so formatting changes are conservatively treated as changes. Paths come only from trusted project/snapshot configuration, must stay under `requirements/` with a `.txt` extension, and reject traversal, intermediate symlinks and sources larger than 1 MiB.

Changed source proposes Stages 0–13, never selective skipping. Missing source/configuration or a relocated baseline source blocks planning rather than claiming no change. Unchanged source proposes no requirements-source rerun, **not** a release approval: tests, models, configuration and toolchain changes are outside this detector. No source contents are returned by the API.

Candidate requirement IDs, model components and test IDs come from the selected run's inventories. They are advisory baseline dependencies, not verified current traces. The text source contains no explicit IDs; the planner deliberately leaves exact changed IDs unresolved until isolated Stage 1 ingestion and Stage 3 analysis. New/deleted requirements may not appear in the candidate inventory. Missing dependency mappings never justify reducing the scope.

The advisory planner does not launch jobs, change `.slreqx`/model/spec files, apply corrections or approve functional changes. Its polling preview is not a frozen execution request. Use the separate frozen execution workflow below for change-driven runs. Automatic selective affected-test execution, verified dependency scheduling and Git/CI triggers remain unimplemented. Existing full regression and MIL/SIL gates remain authoritative.

Planner verification covers unchanged/changed bytes, mandatory release scope, missing/relocated baselines, absent dependency evidence, invalid release selectors and intermediate symlinks. All ten Node test groups pass. Live comparison with `AGENT-FULL-20261020-03` reports UNCHANGED with two candidate requirements mapped to 16 and 11 baseline tests. Browser checks confirm zero source-driven stages versus fourteen release stages and no overflow at 390 pixels. No MATLAB runs or real requirements changes were made during validation.

## Approved change-driven execution

1. Select a comparison run and source-change or release policy. Changed source or release requires all Stages 0–13. An unchanged source without release cannot issue an execution plan.
2. Select a **new** change-driven run identifier and freeze an execution preview. Authenticated `POST /api/execution-plans` accepts only `{ "baselineRunId": "BASE", "release": true }` and returns an immutable plan ID/fingerprint, detection, baseline digest and source snapshot summary. Full records live in sibling `.dashboard-plans`, not the source repository.
3. Review the frozen fingerprint/scope, enter a self-declared operator/team identifier (not authenticated identity), and explicitly approve **isolated execution only**. `POST /api/jobs` accepts `{ "mode": "run", "runId": "CHANGE-001", "planId": "issued ID", "planFingerprint": "issued SHA-256", "approval": { "decision": "EXECUTE_ISOLATED_ONLY", "reviewer": "operator-id", "note": "Execution review" } }`. The server derives Stages 0–13; client ranges are rejected.
4. Source and selected-baseline inputs are rechecked before submission. Stale, unavailable, mismatched or consumed plans return conflict (409). Plan consumption is exclusive and precedes launch: a spawn failure still consumes it. Request a **new** preview, never replay an approval. If the network outcome is unknown, inspect the submitted run before considering another job.
5. The supervisor seals the full fingerprinted plan and approval, independently verifies the **copied** workspace against the approved manifest before any native stage/imported gate/checkpoint, and blocks mismatches with zero stages executed. The manifest covers Git HEAD, copied contracts, tracked/nonignored file bytes, executable bits and tracked deletions, including staged deletions. Bound inputs reject nonignored symlinks/special files. Git metadata and Simulink caches are excluded; toolchain/environment and trusted runtime code are not an OS sandbox or signed supply-chain attestation.
6. The optional selected comparison baseline is entirely fingerprint-bound. When present, it must match the selected snapshot's native requirement inventory and accepted executed Stage 0–3 evidence; failed or inherited gates cannot qualify it. After snapshot verification, its native `{sourceHash, requirements:[{id,contentHash}]}` payload is intentionally provisioned into `requirements/requirements_baseline.json`. The original/seeded hashes, destination and verification are recorded in `request.executionBinding.baselineProvisioning`. `impact-baseline.json` preserves immutable pre-analysis input; the first checkpoint follows successful seeding. The initial approved source checksums describe the snapshot **before** this recorded transformation.
7. `comparisonBaselineAvailable` means baseline provisioning, **not** completed analysis. `freshImpactAvailable:false` in initial binding metadata makes no fresh-output claim; use the independently validated endpoint below. Bound resumes reuse sealed inputs/checkpoints, never reseed or consult live source. Binding/baseline/contract checksums and workspace content/mode/link checkpoints reject mutation. Bound retries are zero.

Polling never replaces the frozen preview. Changing baseline, policy or target run requires a new preview; duplicate submission is disabled. Legacy manual run/range submissions and old checkpoint resumes remain supported, without retroactive execution-approval claims. Native generation/testing still run normally in isolation; execution approval is not semantic approval of generated model changes, repairs, warnings or promotion.

## Fresh native impact evidence

`GET /api/runs/RUN_ID/fresh-impact` returns `VERIFIED` or `BLOCKED`, `resolved`, normalized added/modified/deleted/unchanged IDs and `fullRegressionRequired:true`. The [validator and producer](fresh-impact.mjs) require a bound comparison baseline, accepted newly executed Stage 0–3 native gate/result hashes and run-owned artifact capture. Before ingestion, inherited requirement JSON/manifest are removed; before Stage 3, the preserved baseline digest is checked and inherited impact JSON removed. Successful Stage 3 seals an immutable producer receipt; both HTTP evidence reads and resume verify its saved checksum. Mere artifact presence, timestamps, matching source hashes or process exit cannot establish freshness.

The adapter recomputes SHA-256 of UTF-8 `Title + "|" + Description`, checks native delta classifications and the rewritten baseline, and **unions deletions into normalized changed IDs** (the native `impactedRequirementIds` omits them). Failed/missing/stale gates, changed artifacts, ownership contradictions, invalid/duplicate inventories and absent provenance block resolution. Existing historical runs intentionally remain BLOCKED for fresh impact even when their original stage outputs are VERIFIED.

Block-ordinal IDs can change when text is reordered or deleted; context and metadata are outside the native content hash. Empty changed IDs do not prove absence of functional impact. Verified analysis never authorizes selective regression, functional edits or promotion. Full-regression completion is a separate run outcome.

Verification uses fifteen Node test groups plus legacy and full-range bound **fake** supervisor suites. They exercise stale/replayed approvals, baseline mutation, spawn failure consumption, exact copied bytes/modes/deletions, zero-stage mismatch rejection, fresh native capture, deleted-ID normalization, HTTP freshness/gate/receipt-checksum rejection, request-schema metadata consistency and resume compatibility/tamper checks. Mocked browser checks cover frozen previews surviving polling, baseline/policy/target invalidation, captured execution-only submissions, post-submit duplicate prevention, stage keyboard focus surviving polling and the 390-pixel approval layout; mock requests never reach real approval/job metadata. No real MATLAB pipeline is launched by these tests.

## Persistence and lifecycle

Worker metadata/logs and immutable warning acknowledgements are stored in `RASP_agent_runs/.dashboard-jobs`, outside the source repository. Acknowledgements bind to the gate SHA-256 and become visibly stale if the gate changes; they never change gate status, tolerances, tests, promotion eligibility or correction permissions. A stale record remains available for audit; re-acknowledgement requires a new run rather than overwriting history.

For persisted RUNNING/PREPARING supervisors, the API probes the existing per-run lock with nonblocking `flock`: held means ACTIVE, free means INTERRUPTED, missing/unreadable or failed probes mean UNKNOWN. This derived activity does not rewrite supervisor history. Missing dashboard metadata alone does not imply interruption. Resume of a RUNNING checkpoint requires confirmed interruption; the supervisor remains the final locking/hash authority.

Worker metadata/logs are stored outside the source repository. One worker runs at a time per server. An exclusive `server.lock` prevents a second dashboard process; the supervisor also locks each run. While a worker is active the dashboard refuses graceful shutdown: wait for completion, then stop it with Ctrl+C. Cancellation is intentionally not provided because killing a parent without its descendants could leave MATLAB mutating a workspace during rollback.

If the dashboard is forcibly killed or crashes, its worker may still exist. Do **not** blindly remove the lock or launch another job. Inspect the PID in `server.lock`, the actual process tree, run status and logs; wait for or explicitly terminate only the owned job processes. Only after confirming no worker is active, remove the stale dashboard lock and restart. Persisted RUNNING worker records become INTERRUPTED on restart; they are never marked successful by assumption. The supervisor's checkpoint recovery handles interrupted stage rollback when a safe resume is authorized.

## Verification scope

`node:test` uses a disposable run root and injected in-process fake worker. Tests cover origin/token rejection, validated ranges and fields, fixed worker arguments, duplicate IDs, busy state, refusal to close active work, persisted success/failure, run listing, bounded logs, symlinks, and resume eligibility. The real dashboard is also checked with HTTP GETs against existing completed-run evidence. A real API submission also successfully resumed the already-completed `AGENT-FULL-20261020-03` checkpoint: worker SUCCEEDED, exit code 0 and supervisor COMPLETED, with no MATLAB stage rerun. Evidence/review regression checks additionally cover exact-prefix discovery, attachment headers, traversal and intermediate symlinks, review authentication/input bounds, WARNING eligibility, immutable persistence, hash staleness and held/free/missing supervisor locks. Browser checks verify live Stage 12 metrics and 13 evidence links, warning acknowledgement persistence, interrupted-run display, stable selection across refresh, and a 390-pixel layout without horizontal overflow. Browser-test acknowledgements are removed after validation; real engineering warnings remain unacknowledged. No real MATLAB run is launched by these dashboard tests. Browser verification passed run history, the full-run WARNING timeline, SIL log viewing, explicit plan/confirmation, live progress and a real isolated Stage 0 submission (`WEB-UI-VERIFY-20261022-01`: PASSED, supervisor COMPLETED, worker SUCCEEDED). Browser run-ID validation was corrected for the modern HTML pattern syntax; submitted jobs now automatically become the selected run with the worker log visible. Production hardening remains separate work.
