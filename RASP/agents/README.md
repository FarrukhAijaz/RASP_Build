# RASP stage agents — company adoption and operator guide

RASP is the **Requirements-to-AUTOSAR Simulink Pipeline**. This guide explains how to use the existing repository agents, what the deterministic runtime actually enforces, and what evidence a team must review before accepting generated component code. It is an adoption guide for the current iACC DTC Manager pilot, not a claim that arbitrary company components can already be generated from prose.

## Contents

- [Scope and delivery boundary](#scope-and-delivery-boundary)
- [Acquiring a local checkout](#acquiring-a-local-checkout)
- [Prerequisites](#prerequisites)
- [Generic MATLAB MCP setup without SATK](#generic-matlab-mcp-setup-without-satk)
- [Dedicated MCP stage dispatch](#dedicated-mcp-stage-dispatch)
- [Native graphical benchmark via generic MATLAB MCP](#native-graphical-benchmark-via-generic-matlab-mcp)
- [Optional SATK and historical benchmarks](#optional-satk-and-historical-benchmarks)
- [Inputs and current component limitations](#inputs-and-current-component-limitations)
- [VS Code discovery and agent selection](#vs-code-discovery-and-agent-selection)
- [Safe prompts and operator commands](#safe-prompts-and-operator-commands)
- [Stage inventory](#stage-inventory)
- [Shared artifacts, not magical memory](#shared-artifacts-not-magical-memory)
- [Execution](#execution)
- [Gates, checkpoints and rollback](#gates-checkpoints-and-rollback)
- [Bound change-driven runs](#bound-change-driven-runs)
- [Correction policy and boundaries](#correction-policy-and-boundaries)
- [Warnings and review](#warnings-and-review)
- [Evidence and local delivery acceptance](#evidence-and-local-delivery-acceptance)
- [Team onboarding and troubleshooting](#team-onboarding-and-troubleshooting)
- [Verification and historical delivery scope](#verification-and-historical-delivery-scope)

## Scope and delivery boundary

The intended workflow is:

**reviewed requirements + filled test cases + approved structured model/AUTOSAR specifications → agent-coordinated deterministic isolated Stages 0–13 → generated AUTOSAR Classic C/headers/ARXML → MIL/SIL evidence → checksummed local artifact package.**

Section 6 is implemented as eleven workspace custom agents in [`.github/agents`](../.github/agents) plus a deterministic [Bash supervisor](runtime/supervise.sh). Ten specialists own the stage ranges in [stage_contracts.json](stage_contracts.json); `rasp-supervisor` coordinates evidence review and invokes the executable. The executable serializes native runners; it does not call an LLM, synthesize arbitrary algorithms, or automatically repair a failing model.

The current mapping preserves implicit Sender-Receiver access: generated component code uses **`Rte_IRead_*` / `Rte_IWrite_*`**, not a promised switch to explicit `Rte_Read` / `Rte_Write`. The current specification defines:

| Runnable and matching C symbol | ARXML event |
|---|---|
| `iacc_dtc_manager_Init` | `Event_iacc_dtc_manager_Init`, `InitEvent` |
| `iacc_dtc_manager_Step` | `Event_iacc_dtc_manager_Step`, `TimingEvent`, period 0.01 s |

Native Stage 6 mapping and Stage 6/11 validation now check event names, exact runnable references and matching symbols; Stage 11 compares these structures against the Stage 6 export. **This is current source behavior, not proof that historical archives contain the new InitEvent.** See [verification scope](#verification-and-historical-delivery-scope).

**No ECU deployment is included.** Host compilation/SIL, MathWorks RTE/BSW stubs and an ARXML timing event do not provide production RTE generation, ECU OS scheduling, BSW integration, flashing, hardware-in-the-loop validation, safety certification or target qualification. The 10 ms rate remains a declared model assumption. Promotion of isolated output into approved source, remote publication and downstream ECU integration are separate human-owned activities. See [AUTOSAR mapping boundary](../autosar/mappings/README.md).

## Acquiring a local checkout

Start at the [root README](../README.md), [pipeline specification](../Script.md) and repository-owned [RASP workflow skill](../.github/skills/rasp-workflow/SKILL.md). RASP's own agent/skill definitions are distinct from the optional third-party SATK catalog.

**Local clean-clone source completeness is verified at revision `4386024bc0b5c126c1d19249bc7bafecc039500f`.** A fresh local clone contained 1,316 files, all eleven agents and the workflow skill, fourteen stage entrypoints, 24 graphical MATLAB helpers and the required inputs/specifications. Runtime/contracts/schemas/tests and the optional dashboard are tracked. All 163 LFS files were materialized from 118 locally available objects and hash-verified, with no remaining pointers. The frozen manifest validated 43/43 files. Source-only validation passed 36 Node tests, both fake-supervisor suites and shell syntax checks; the clone remained clean.

This check used local Git/LFS objects without network downloads or MATLAB execution. It does not verify remote LFS availability, full engineering acceptance, a published release or every installation environment. Cloning transfers committed files, not uncommitted additions; a supervisor snapshot's local overlay is not a distribution mechanism for another workstation. Verification evidence is coordinator-local under `files/cleanclone-readiness-4386024/verification-outcome.json`, not a clone-distributed artifact.

For an organization-approved repository URL and reviewed revision, the acquisition sequence is:

```bash
# Replace URL and revision placeholders with values supplied by the release owner.
git clone <approved-repository-url> RASP
cd RASP
git checkout <reviewed-revision>
git lfs install --local
git lfs pull
git lfs fsck
git status --short
```

These are onboarding templates, not commands to reset or replace this existing dirty checkout. Downloads need the organization's access/network permissions; use its approved offline distribution procedure if applicable. Never use `git clean`, reset local work, or manufacture missing inputs to make installation appear successful.

Before execution, the release owner must verify that the selected revision or reviewed source bundle contains `RASP.prj`, native stage scripts/configuration, requirements/model/AUTOSAR specifications, real workbook/model/LFS assets, `.github/agents` and the RASP workflow skill, plus `agents/runtime`, contracts, schemas and focused tests. Include `orchestration/` only if distributing that optional interface. Missing runtime files mean **incomplete delivery**, not a reason to fall back to ad-hoc source execution. A source bundle needs its own inventory/checksums and an appropriate Git HEAD for the supervisor; do not invent revision provenance.

Historical Stage 13 packages verify their own engineering payloads. They do not establish current source-distribution completeness. Links to sibling `RASP_agent_runs` archives are workstation evidence and may be absent on a new clone. Preserve historical archives and frozen benchmark guidance unchanged.

## Prerequisites

### Engineering workstation

Use a trusted Linux/GNU environment matching the validated pilot, with sufficient disk space for local clones, model builds, logs, rollback snapshots and publication archives. The configured MATLAB/Simulink release is **R2024b**. The runtime defaults to `/usr/local/MATLAB/R2024b/bin/matlab`; a trusted operator may set `RASP_MATLAB_BIN` to another installed executable. Changing the executable does not certify another MATLAB release or toolchain.

MATLAB itself and the following installed products are checked by [Stage 0](../pipeline/stage0_project_initialization/validate_stage0.m):

- Simulink; Stateflow; Requirements Toolbox;
- Simulink Test; Simulink Check; Simulink Coverage;
- AUTOSAR Blockset; Simulink Coder; Embedded Coder;
- Simulink Report Generator; MATLAB Report Generator.

Have usable licenses for the APIs used by the stages, including model generation, Test Manager, AUTOSAR export/code generation and SIL. Stage 0 checks installed product names with `ver`; it is **not** a complete license-checkout, exact release, compiler or capacity certification. Native stages can still fail when a license cannot be checked out.

Required host tools are **Bash, Git, Git LFS, jq, flock, timeout, tar, gzip, find, sha256sum and standard GNU utilities**, plus **gcc and clang-tidy** for Stage 11 and a working MATLAB-supported C/C++ build toolchain for code generation/SIL. Stage 11 uses C99 strict gcc compilation and clang-tidy checks `clang-analyzer-*`, `bugprone-*`, `cert-*`. A generated-code compiler warning or unapproved analyzer finding is blocking; stub warnings are separately recorded. Polyspace Bug Finder is not mandatory for this pilot: absence is explicitly recorded as a warning and the implemented analysis uses gcc/clang-tidy. The code probes `license('test','Polyspace_Bug_Finder')`; do not present that probe as an executed Polyspace analysis or full MISRA certification.

The local checkout must have a Git HEAD, `RASP.prj`, configuration, native stage scripts and real model/test binary assets. Materialize Git LFS content locally before execution; run creation does not download LFS objects or fetch remote changes. Opening the existing project is what Stage 0 validates; the agent pipeline does not bootstrap a missing project from nothing.

Node.js **18 or later** is required for the supervisor's MATLAB-log streaming filter, including legacy/unbound execution and resumed MATLAB stages. It is also required for approval-bound validation and the dependency-free [dashboard](../orchestration/README.md). A legacy supervisor execution is not Node-free; contract-only CLI planning does not invoke the filter. Direct native MATLAB commands bypass supervisor isolation and filtering and are development entrypoints, not an agent execution workaround.

### Interfaces and operating modes

| Path | Requirements and boundary |
|---|---|
| Deterministic supervisor | Complete source distribution, MATLAB/products/licenses and host tools above. Serial batch execution with persistent evidence; no LLM specialist calls. |
| VS Code RASP agents | Compatible Copilot Chat/custom-agent harness, organization-permitted model/provider, generic MATLAB MCP server `matlab`, and allowed tools/approvals. Dedicated MCP dispatch is implemented with the operator-serviced protocol below; the coordinator verified live Stage 0 only. Stages 1–12 through MCP and live VS Code multiagent execution remain unverified. Batch stays default. |
| Optional dashboard | Node.js/npm and complete `orchestration/` files; no npm package installation required. Loopback-only trusted-operator interface, not an AI agent dispatcher. |
| Optional SATK | Additional tools/skills for separately identified toolkit workflows. Not required to install RASP or configure generic MATLAB MCP. |

n8n, Codebeamer, cloud services and remote orchestration are not prerequisites and are not implemented as part of this pipeline. “Local” does not promise offline inference: hosted AI providers may require network access and receive supplied context under organization policy. Installation downloads, license availability and server telemetry are separate from model inference. An air-gapped or local-model deployment has not been certified.

## Generic MATLAB MCP setup without SATK

Use the official [MATLAB MCP Server](https://github.com/matlab/matlab-mcp-server) independently of SATK. The former `matlab-mcp-core-server` URL now redirects there. Its generic tools include `detect_matlab_toolboxes`, `check_matlab_code`, `evaluate_matlab_code`, `run_matlab_file` and `run_matlab_test_file`; they are not SATK's `model_read`, `model_edit` or `model_test` tools. RASP agent tool references use the server name **`matlab`**.

The current publisher documents MATLAB **R2021a+** for the generic server and **R2023a+** for existing-session connection. RASP's validated pilot remains **R2024b**; a server minimum is not certification of another pipeline release. Review the publisher's current release, license/security guidance and organization approval, acquire the matching platform binary, record its version/checksum, and grant executable permission on Linux. Check the **chosen/pinned binary's `--help`** before using flags or assuming session defaults: current upstream capabilities need not match an existing installation. A prebuilt binary avoids requiring Go; building from source is an alternative, not a baseline prerequisite. Do not install SATK to satisfy this procedure.

The coordinator's read-only local binary inspection reported the legacy-named `matlab-mcp-core-server` **v0.9.1**. Its help advertises `--matlab-session-mode=new|existing` (not `auto`), `--matlab-display-mode=nodesktop|desktop`, `--matlab-root`, `--initial-working-folder` and `--disable-telemetry`. This is binary-help evidence only, not a started-server/session test; verify every template flag, including logging, against the binary actually selected. No installation, configuration or session modification was performed for that check.

On Linux, use a short private `--log-folder` path rather than a deeply nested evidence directory: this server can create Unix sockets under its log/session location and fail with `socket path is too long` before MATLAB launches. Allocate an owned directory with `mktemp -d /tmp/rasp-mcp.XXXXXX`, pass its inspected absolute path and preserve logs in durable evidence after terminal completion. Do not reuse another user's directory. A startup failure is not permission to force-recover an uncertain run: preserve it, inspect launch/claim/process evidence and obtain approval for any new attempt. For a workspace configuration, keep workstation-specific paths/session IDs local; recreate temporary directories and choose a fresh session ID after reboot or before a new run.

### Select the VS Code harness and configuration scope

Select the intended local-workstation session/harness before configuring MCP. The two schemas below are **alternatives**, not interchangeable files to duplicate. Configure one server named `matlab`, merge into any existing file without overwriting other entries, and use reviewed absolute paths. These examples are templates only; no live machine configuration is supplied.

**Current Copilot harness:** use workspace-root `.mcp.json` or personal `~/.copilot/mcp-config.json` (`$COPILOT_HOME/mcp-config.json` if configured), with top-level **`mcpServers`**. [VS Code's configuration reference](https://code.visualstudio.com/docs/agents/reference/mcp-configuration) describes workspace guided-setup availability and personal scope. Use **Chat: Open Customizations → MCP Servers** or **MCP: Add Server** with the Copilot harness selected.

```json
{
  "mcpServers": {
    "matlab": {
      "type": "stdio",
      "command": "/absolute/path/to/matlab-mcp-server",
      "args": [
        "--matlab-session-mode=new",
        "--matlab-root=/absolute/path/to/MATLAB/R2024b",
        "--initial-working-folder=/absolute/path/to/RASP",
        "--log-folder=/absolute/path/to/RASP/logs/mcp",
        "--disable-telemetry=true"
      ],
      "env": {
        "RASP_MCP_SESSION": "dedicated",
        "RASP_MCP_SESSION_ID": "RASP_SESSION_001",
        "GIT_PAGER": "cat",
        "PAGER": "cat"
      },
      "tools": ["*"]
    }
  }
}
```

**Editor-managed Local compatibility:** `.vscode/mcp.json` uses top-level **`servers`**, as in the publisher's VS Code example. This is not the Copilot harness's native schema; eligible editor definitions may be forwarded, but do not assume all fields or tools transfer. The [Local compatibility reference](https://code.visualstudio.com/docs/agents/reference/mcp-configuration#_editor-managed-configuration-for-local-harness-compatibility) documents this boundary. Current VS Code guidance deprecates the Local harness, with removal planned for February 2027; verify the installed client rather than assuming identical behavior.

```json
{
  "servers": {
    "matlab": {
      "type": "stdio",
      "command": "/absolute/path/to/matlab-mcp-server",
      "args": [
        "--matlab-session-mode=new",
        "--matlab-root=/absolute/path/to/MATLAB/R2024b",
        "--initial-working-folder=/absolute/path/to/RASP",
        "--log-folder=/absolute/path/to/RASP/logs/mcp",
        "--disable-telemetry=true"
      ],
      "env": {
        "RASP_MCP_SESSION": "dedicated",
        "RASP_MCP_SESSION_ID": "RASP_SESSION_001",
        "GIT_PAGER": "cat",
        "PAGER": "cat"
      }
    }
  }
}
```

Set `GIT_PAGER=cat` and `PAGER=cat` in the **MCP server launch environment**, not just the supervisor shell. The dedicated MATLAB process inherits the server's environment; an already-running server/MATLAB does not receive configuration edits. A dedicated Stage 1 run stalled on an interactive Git pager until that owned pager was terminated. Stage 1 now also uses `git --no-pager` for its source-revision lookup. Preserve a stalled run and verify its bound receipt/gate before considering recovery; terminating a pager or receiving an MCP response is not stage acceptance.

Create the chosen log directory before starting the server. `--matlab-root` is the MATLAB **installation root, without `/bin`**; it differs from the supervisor's `RASP_MATLAB_BIN` executable path. Shared configuration must not contain credentials or a maintainer's machine-specific paths. Personal configuration is not a secret store.

### Own a new session or explicitly share an existing session

The examples select **`new`** to avoid silently attaching to another loaded MATLAB session. The `env` stanza provisions a dedicated stage-capable process at launch; it must not relabel an existing shared process. For diagnostics alone, the dedicated environment stanza is unnecessary. A server-owned session by itself does not confer supervisor snapshot/gate protection: use the [dedicated dispatch protocol](#dedicated-mcp-stage-dispatch), never direct stage calls.

If the operator instead needs an **existing, individually owned** R2024b session:

1. Run the generic server's one-time MATLAB-side setup for that release, using reviewed absolute paths:

   ```bash
   /absolute/path/to/matlab-mcp-server --setup-matlab --matlab-root=/absolute/path/to/MATLAB/R2024b
   ```

2. Restart MATLAB if required to load the installed MATLAB MCP Server Toolbox. In the intended session, run **`shareMATLABSession()`**. This is the generic initialization; **`satk_initialize` is not required**.
3. Replace the configuration's `args` with `--matlab-session-mode=existing`, the chosen `--log-folder` and telemetry setting. Do **not** combine existing mode with `--matlab-root`, `--initial-working-folder` or `--matlab-display-mode`. Set/verify the intended working folder through the connected session rather than those startup flags.
4. Keep that MATLAB session open, restart/reconnect the MCP server, and verify its identity. The publisher states that the most recently shared session is selected when several exist. Do not share another user's session or close unrelated models/dictionaries to obtain isolation.

Current upstream documentation describes an `auto` mode that may attach to a shared session or start a new one; this mode is **not advertised by the locally inspected v0.9.1 binary and has not been verified locally**. Do not assume its availability or default behavior: check the pinned binary's `--help`. Use any supported automatic attachment only when that fallback is explicitly acceptable for diagnostics, never to provision dedicated stage execution. A configured server or MATLAB extension “connected” indicator alone proves neither session ownership nor a successful tool call.

### Verify tools, policy and transport without running stages

Review server trust/tool approval requests. Inspect **MCP Servers** and its output, then ask the selected RASP agent to use server `matlab` for `detect_matlab_toolboxes` and a low-impact `evaluate_matlab_code` call such as `disp(version); disp(matlabroot); disp(pwd);`. Check the actual tool-call inputs/output and intended MATLAB identity; a plausible chat answer is not verification. Installed products do not prove license checkout or compiler readiness. Do not launch a pipeline, open/change models, or claim specialist delegation from this connection test.

The server's source-code license does not supply MATLAB or paid toolbox entitlements. Use MATLAB/products according to their applicable licenses. The publisher states that MCP servers must not be shared by multiple users; a per-operator session is not a shared company service. Contact MathWorks for centralized/shared-use requirements. Its anonymized usage telemetry is enabled by default; the templates explicitly opt out with `--disable-telemetry=true`. This does not disable an AI provider's separate processing/telemetry or prove air-gapped operation.

The runtime owner reports the generic-MCP transport implementation complete with the API below. Final owner-reported validation: `node --test agents/runtime/mcp-transport.test.mjs` passed **8/8 tests**, covering log-diary integration, gate-byte tampering, stale/replayed requests/receipts, timeout, interruption, cancellation, late-quiescence recovery, missing-session admission and one-use lock/session binding. Explicit-batch `test_supervisor.sh` and `test_bound_supervisor.sh` suites passed; Bash/Node syntax, changed JSON parsing and editor diagnostics were clean; MATLAB Code Analyzer on `rasp_execute_stage.m` reported zero issues. These results are owner-reported, not an independent documentation-subtask run. The coordinator subsequently reran **8/8 MCP fixtures** and verified **live dedicated MCP Stage 0** as described below. **Stages 1–12 have not been revalidated through MCP; live VS Code multiagent execution remains unverified.** Neither this bounded smoke nor passing fixtures establishes full engineering acceptance or remote-acquisition readiness; the separate local clean-clone check establishes source completeness only.

The coordinator's `standalone-mcp-smoke-01` used a separately spawned local generic MCP **v0.9.1**, explicit `new` mode, MATLAB root `/usr/local/MATLAB/R2024b`, `nodesktop`, telemetry disabled and dedicated/matching-session launch environment. It serviced a fresh supervisor Stage 0 request: the run completed, all four gate criteria passed (including required products), and the bound receipt was `COMPLETED`, `exitCode=0`, gate SHA-256 `2bbedf3f9a805a571abc92e55b3cea7d0b634e73edb416844e551165cf6f27f5`. The actual dedicated MATLAB process was stopped and its `/proc` entry confirmed absent; shared MATLAB was not used for the stage. Evidence is coordinator-local at `/home/saijaz/.copilot/session-state/d01a1ad9-556f-4e26-9d6c-2b73d5288258/files/standalone-mcp-runs/standalone-mcp-smoke-01`, **not a clone-distributed path**. These are coordinator-reported results, not this documentation subtask's rerun; product presence does not establish every downstream license checkout or toolchain readiness.

### Dedicated MCP stage dispatch

For approved MCP execution, provision a **new, exclusive RASP MATLAB process externally** using the server launch `env` stanza shown above. Replace `RASP_SESSION_001` with the operator-provisioned session identity and use exactly the same identity for the supervisor. Those environment values must be inherited at process launch; never use MATLAB `setenv` in an already running/shared session to satisfy admission. Leave the user's shared MATLAB session untouched. The existing/auto connection instructions above are for individually owned diagnostics, not a shared-session-safe stage backend.

An environment declaration is not itself exclusivity. Confirm that server `matlab` launched the intended fresh process and is not attached to a shared process. First dispatcher admission rejects an open project, loaded block diagrams/libraries or dictionaries. Do not close unrelated objects to bypass this check. The process lease binds the dedicated process to **one run/session**; provision a fresh process for another run. Stages retain global cleanup, so they must not execute in a shared MATLAB session even though dispatcher cleanup restores working folder, path, environment and file-generation settings.

After separate approval of source snapshot, range and inputs, start the shell supervisor and keep it running in a **managed background job** while the owning agent services requests:

```bash
RASP_MATLAB_BACKEND=mcp RASP_MCP_SESSION_ID=RASP_SESSION_001 \
  bash agents/runtime/supervise.sh run COMPANY-MCP-001 0 12
```

Use the harness's managed-background facility; do not wait synchronously for the supervisor to finish before servicing requests. It holds the run lock while waiting. The default run root is sibling `RASP_agent_runs`; `RASP_AGENT_RUNS_DIR` may select an approved root **outside source**. This direct CLI is unbound execution, not the dashboard's persisted fingerprint/approval workflow. Do not fabricate a dashboard binding or infer approval from backend selection.

Discover the current pending request and status, adjusting only the approved run root:

```bash
RUN_DIR=../RASP_agent_runs/COMPANY-MCP-001
jq . "$RUN_DIR/status.json"
jq -r .requestFile "$RUN_DIR/active-mcp.json"
```

Before publication, absence of `active-mcp.json` is not success. The stage log also prints `RASP_MCP_REQUEST=...`. Requests reside at `<run_dir>/mcp-stage-<stage>-attempt-<attempt>/<request-uuid>/request.json`, preserving immutable prior attempts/recovery. Read the pending request, including its workspace, and use its **canonical absolute request-file path**, not a guessed path or an earlier attempt. Never edit a request.

The owning specialist calls generic server `matlab`'s **`evaluate_matlab_code`** with only the native dispatcher entrypoint, substituting the verified workspace/request paths:

```matlab
addpath('<isolated-workspace>/agents/runtime');
rasp_execute_stage('<canonical-absolute-request-file>');
```

The dispatcher admits only the fixed thirteen native MATLAB entrypoints (Stages 0–12), checks sealed contract/source/request hashes, and atomically claims each one-use request. It executes the native script in function scope and writes an atomic, bound completion receipt after cleanup. The shell supervisor independently revalidates that receipt and the existing native gates before advancing. MCP response text, chat narration, a successful tool connection or an old report is not completion evidence. The supervisor does not automatically call or delegate to an LLM specialist: an owning agent must actually service each pending request.

Do not invoke `run(stage)`/`run_matlab_file` for stage execution, use SATK tools, launch terminal MATLAB for an MCP request, call internal claim/complete helpers, fabricate receipts or silently fall back to batch. Batch remains the default and can be selected explicitly with `RASP_MATLAB_BACKEND=batch` for a separately approved batch run. Stage 13 remains shell even in an MCP-backed range; request `0 13` only when packaging is also approved. The dashboard remains its existing default batch workflow; no MCP transport UI integration is provided.

**Timeout/interruption fails closed as `UNCERTAIN`.** Retain the workspace and snapshot: do not roll back, retry or resume native work while the dedicated process may still be executing. The supported lifecycle commands are:

```bash
# Irreversibly revoke the current request; does NOT stop MATLAB or prove quiescence.
node agents/runtime/mcp-transport.mjs cancel "$RUN_DIR"
# Uncertain active-run recovery only: verifies a late bound receipt if present/valid.
node agents/runtime/mcp-transport.mjs recover "$RUN_DIR"
# Resume uses the original run's sealed backend/session, not new environment overrides.
bash agents/runtime/supervise.sh resume COMPANY-MCP-001
```

Cancellation marks supervisor state `UNCERTAIN`; it is not a safe rollback/retry authorization. `recover` is read-only receipt verification for an **uncertain active run**, not general completed-run inspection. Normal completion clears `active-mcp.json`; inspect retained status, stage results and receipts for completed-run evidence instead. Failed uncertain-run receipt verification means remain blocked. Normal resume revalidates a late completion receipt and only after receipt-proven quiescence can restore/reissue the request under supervisor rules. Environment changes cannot switch an existing MCP run to batch. Do not force resume, delete evidence, invoke internal `claim`/`complete` CLI or replace a receipt with a stopped-process assertion. If MATLAB is killed without a receipt, automatic recovery is unavailable; no force/stopped-attestation recovery command exists.

## Native graphical benchmark via generic MATLAB MCP

The **core_and_graphical** standalone scope includes the native graphical candidate builder and native Simulink Test trajectory runner. The implementation owner reports live verification through generic MATLAB MCP `evaluate_matlab_code`: **535/535 workbook rows, 9/9 frozen-candidate trajectories (54/54 samples), 14/14 helper fixtures**, and zero Code Analyzer issues across thirteen source helpers. No SATK tools were called and no terminal MATLAB CLI was invoked. In that earlier run SATK was not removed from the MATLAB path; its evidence demonstrates native execution without SATK calls. The coordinator subsequently verified **SATK-absent-path native acceptance** in a fresh process, as recorded below. These are owner/coordinator-reported results, not a documentation-subtask rerun.

Final standalone acceptance used another **new generic-MCP MATLAB R2024b Update 3 process**, leaving shared MATLAB untouched. Before adding source paths, preflight asserted that neither `agentic-toolkits/simulink` nor `simulink-agentic-toolkit` was on MATLAB path, and `which()` returned empty for `satk_initialize`, `model_read`, `model_edit`, `model_test`, `applySFAutolayout` and `utils.sfCheckChart`. The existing native verification helper then passed **535 workbook rows, zero failed/invalid rows or errored scenarios, 9 cases/54 matching samples, 14 fixtures and thirteen zero-issue analyzer records**. Persisted client proof records `satkAbsentFromPath=true`, `nativeValidationPassed=true` and `ownedMatlabProcessStopped=true`; the owned process was stopped and `/proc` absence confirmed.

Latest evidence is coordinator-local, not clone-distributed: `/home/saijaz/.copilot/session-state/d01a1ad9-556f-4e26-9d6c-2b73d5288258/files/standalone-native-clean-01/native_validation_evidence.json`, with client proof `standalone-native-clean-client.json`. Earlier repository evidence and frozen/historical artifacts were not replaced. This verifies the bounded native benchmark with SATK absent from the MATLAB path, **not SATK uninstallation** or universal workstation certification; the generic MATLAB MCP connector and licensed MATLAB/Simulink Test remain required. Core Stages 1–12 through MCP, live VS Code multiagent execution and remote-acquisition readiness remain unverified. The separate local clean-clone check establishes source completeness, not these engineering/runtime outcomes.

This benchmark is separate from pipeline Stage 4/8/10 acceptance. Supported Stage 4 component kinds remain unchanged; no arbitrary decision-component synthesis, AUTOSAR/SIL certification or general reference equivalence follows. Historical external-reference preparation remains optional SATK-dependent and unchanged.

### Native benchmark entrypoint and evidence

For this explicitly requested, separately approved benchmark, select **`rasp-model-generation`** and use server `matlab`'s `evaluate_matlab_code` to call the bounded `verify_decision_native_migration(E)` helper in a dedicated session with reviewed absolute checkout paths and fresh owned output. Core input/output schemas do not apply to this separate benchmark; this permission does not authorize arbitrary expressions, new component kinds or replacement of core gates/artifacts. Core Stage 4 remains supervisor-only. The helper refuses to overwrite an existing evidence directory; choose a **fresh** directory for any future execution, never reuse the completed evidence location:

```matlab
R = '/absolute/path/to/RASP';
S = fullfile(R,'pipeline','benchmarks','dcsn_mkng_iaccm');
E = fullfile(S,'native_validation_NEW_APPROVED_RUN');
addpath(fullfile(R,'tests'));
evidence = verify_decision_native_migration(E);
```

The [verification helper](../tests/verify_decision_native_migration.m) establishes source paths and calls `build_decision_graphical_candidate`, `prepare_decision_native_trajectories`, `run_decision_native_trajectories`, the existing `run_decision_benchmark`, three focused fixture files and Code Analyzer. This is an explicitly scoped benchmark helper, **not** a direct stage-execution workaround; pipeline stages still require dedicated dispatcher admission and supervisor gates.

Native trajectories use a Simulink Test baseline `TestFile`, mapped inputs and baseline signal criteria, without a harness. The runner calls the test file's native `run('Parallel',false)` and exports Simulink Test results. `matlab.unittest` fixtures test helpers, not a reimplementation of the model algorithm. The builder now emits native `>=` in normal operand order; the old reversed-`<=` SATK workaround is removed from the current recipe generator. Frozen/historical recipes are not rewritten.

Completed live evidence is in [`native_validation_20261121_final`](../pipeline/benchmarks/dcsn_mkng_iaccm/native_validation_20261121_final):

- `native_validation_evidence.json`: `allPassed=true`, source/analyzer hashes, fourteen fixture outcomes, workbook/trajectory totals and four retained historical-helper hashes.
- `candidate/graphical_build_recipe.json` and `candidate/dcsn_mkng_iaccm_graphical.slx`: native construction recipe and generated candidate.
- `trajectories/native_trajectory_preparation.json`, `native_trajectories.mldatx`, `rasp_iaccm_trajectories.slx`, `inputs_01.mat`–`inputs_09.mat` and `expected_01.mat`–`expected_09.mat`: prepared native cases/input/baselines.
- `trajectory_results/native_trajectory_report.json`, `native_trajectory_results.mldatx` and `trace_01.mat`–`trace_09.mat`: native results and traces.
- `workbook/decision_benchmark_report.json` and `trace_Scenario_1.mat`–`trace_Scenario_6.mat`: six independently reset workbook scenarios.

The frozen manifest SHA-256 is `ddbceabb0992abd4c7375662f86bfdff5ce27f2cc09f790eb92ac92be0ee9eee`; candidate and test-copy SHA-256 are `74f4abece90099015c67c3bbe0fbe176f210f4b966574461550d839e36c29c4c`. Every manifest-listed frozen file is hashed before preparation/run and again at verifier completion. The runner checks candidate, owned model, native test file and input/baseline hashes before load, plus the owned model after simulation. The verifier checks four historical helper hashes before/after. This is bounded preservation evidence for the frozen package and those helpers, **not a comprehensive external-source-tree before/after audit**.

The implementation rejects preloaded/shadowed model names and the shared `DcsnMkngIACCM`, verifies the canonical loaded filename, and closes only its matching owned model/test file. It performs no global close/clear/SDI cleanup; unrelated tests/results are retained. The verifier restores MATLAB path and never changes working folder. These benchmark-specific ownership safeguards do **not** make pipeline stages shared-session safe: stages retain global cleanup and require a separately provisioned exclusive process.

The new 9/9 result is agreement with **frozen candidate expectations**, not the external Stateflow reference. The historical external-reference boundary finding remains **8/9 trajectories and 50/54 mode samples**, including the unresolved overlap-policy difference below. No transition-priority fitting or baseline correction was performed.

## Optional SATK and historical benchmarks

RASP agents coordinate reviewed requirements, persistent scripts, approval gates and evidence using their own workflow. SATK optionally adds Simulink inspection/editing/testing tools and skills; neither toolkit nor generic MCP replaces stage contracts or proves requirement satisfaction. The native batch supervisor does not require SATK. The following benchmark history uses additional toolkit capabilities and must not be read as mandatory RASP installation instructions.

For the separate DcsnMkngIACCM MIL-first benchmark, the operator selected MCP execution instead of terminal/batch execution. This connection requires the MATLAB-side MCP components and an explicitly shared session. Initialize the installed toolkit with `satk_initialize` in the intended MATLAB session, keep it open, and reconnect the client's MCP server. A MATLAB extension's connected indicator alone does not prove that the agent can execute an MCP call. Do not attach experimental benchmark scripts to another user's loaded models or close all models/data dictionaries to obtain isolation.

For delegated benchmark work, assign exact repository-relative output paths and disjoint file ownership. Before handing off, each implementation agent must confirm that every requested file exists at its assigned path and that each MATLAB test class matches its filename. Helper tests belong in `tests/`, not beside benchmark implementation scripts. The coordinator then runs the focused tests through the approved MATLAB connection; a file-discovery error is a blocked validation, never a passing test or evidence of a model defect.

The benchmark adapter in [`pipeline/benchmarks/dcsn_mkng_iaccm`](../pipeline/benchmarks/dcsn_mkng_iaccm) is separate from the DTC Stage 4/8/10 gates. Its hash-bound workbook importer was checked against six supplied scenarios totaling 535 rows and 11 focused helper tests. The typed SimulationInput builder's six helper tests were rerun successfully after removing the duplicate `LoadExternalInput` configuration; `setExternalInput(dataset)` supplies the external input configuration itself.

The reference is a standalone subsystem file, not a directly runnable model. The [reference adapter](../pipeline/benchmarks/dcsn_mkng_iaccm/prepare_decision_reference_adapter.m) creates an isolated wrapper with model-workspace calibration/signal bindings and a byte-identical subsystem copy. The [exact comparison runner](../pipeline/benchmarks/dcsn_mkng_iaccm/run_decision_reference_comparison.m) verifies all frozen files, active input helper hashes, source hashes and output types/sample grids. The [first exact reference replay](../artifacts/benchmarks/dcsn_mkng_iaccm/reference_replay_v2/workbook_comparison/reference_comparison_report.json) failed compilation in all six scenarios: the reference chart explicitly types `IACPS_vIACC2TarSpd` and `IACSL_vIACC1TarSpd` as `uint8`, unlike the approved `single` benchmark inputs. This is an interface incompatibility, **not a measured behavioral mismatch**. Do not silently cast workbook inputs or change chart data types; obtain approval and label any normalized comparison separately. No identical-typed-input equivalence claim is supported by that failed run.

The user approved a **native-interface replay**, keeping the subsystem byte-identical and converting only the two target-speed inputs to `uint8`. The [measured native comparison](../artifacts/benchmarks/dcsn_mkng_iaccm/reference_native_v2/workbook_comparison/reference_comparison_report.json) matched **535/535 workbook expectations and 535/535 frozen candidate mode outputs**, across all six independently reset scenarios, with zero simulation errors. All converted target-speed values were already exactly representable integers: **zero rounding changes**, although their types differ from the candidate's `single` inputs. Per-row original/native target speeds and per-scenario traces are retained. The wrapper names its mode output signal explicitly for Dataset logging and reads back interface/output/solver settings before saving. Both reference helpers are Code Analyzer clean. Source model, data specification and all 43 frozen files were hash-verified after replay.

This is bounded workbook agreement, **not general equivalence**. The reference has no observed overlap diagnostic and uses Stateflow transition priority, whereas the candidate holds its mode and flags multiple enabled transitions. The workbook intentionally avoids such overlaps. The [native reference boundary replay](../artifacts/benchmarks/dcsn_mkng_iaccm/reference_boundary_v2/comparison_summary.md) matched **8/9 frozen candidate trajectories and 50/54 mode samples**, with zero simulation errors or numerical target-speed conversion changes. The deliberate overlap case differed at 20–50 ms: reference modes `[0 2 1 4 4 4]` versus candidate `[0 2 2 2 2 2]`, with candidate overlap true from 20 ms. This measured ambiguity-policy difference must remain visible, not be repaired by learning reference priority or changing frozen baselines. Nine timestamped traces and native Simulink Test exports are retained. Both internal and external mode logs agree despite a duplicate-name warning; the recorder selects the external output by block path. Original sources, the native workbook adapter, separate boundary test copies and all 43 frozen files remain hash-verified. Native target-speed conversion rejects out-of-range values rather than silently clipping them, and every rounding change must be reported if later test inputs are fractional.

The [trajectory preparer](../pipeline/benchmarks/dcsn_mkng_iaccm/prepare_decision_reference_trajectories.m) creates a new owned adapter copy and projects only frozen mode expectations into persistent Gherkin baselines. Run `model_test` with full compilation on this copy, preserving the nine ordered result sets. The [result recorder](../pipeline/benchmarks/dcsn_mkng_iaccm/record_decision_reference_trajectories.m) takes the preparation metadata path, freeze directory and those nine `sltest.testmanager.ResultSet` objects; it checks case identities, actual output timestamps/types, duplicate-mode agreement and baseline-only failure classification before exporting results. Both helpers refuse existing output directories; neither reruns simulations or derives expected values from reference outputs. Keep loaded-model identity and added-path ownership explicit.

The independently generated **graphical v3 candidate** has six Stateflow states, 21 guarded transitions plus its default transition, and no MATLAB Function blocks. Its [original-workbook replay](../artifacts/benchmarks/dcsn_mkng_iaccm/graphical_v3/workbook_mil/decision_benchmark_report.json) passed **535/535 rows across six independently reset scenarios**, with zero mismatches, overlaps, invalid rows or simulation errors. Nine independently specified exact-trajectory [Gherkin baseline cases](../artifacts/benchmarks/dcsn_mkng_iaccm/graphical_v3/trajectory_tests/decision_trajectory.feature) also passed with full compilation and zero tolerances. These cases include strict/inclusive speed boundaries, initialization, overlap handling and health-dependent error exit. The original conditional Gherkin initialization case still has two assessment-evaluation errors; it is **not passed** or silently replaced. Exact-trajectory tests provide separate evidence while the conditional assessment limitation remains unresolved. The builder, graphical recipe generator, Stateflow installer, trajectory writer, input helper, runner and source validator are Code Analyzer clean.

Requested block parameters must be read back before saving: a successful editing response is insufficient. In the historical installed-toolkit run, native creation/configuration left requested `>=` operators as `<=`; that historical graphical recipe represented `a >= b` as `b <= a`, preserving requirement semantics and source mappings. The current native migration emits `>=` in normal operand order and removes that workaround; frozen/historical recipes remain untouched. Parameter verification remains fail-closed; only the Sum block's cosmetic `|` separator is normalized. The earlier v2 results (501 matches, 34 mismatches; six of nine baseline cases passed) remain diagnostic evidence, not current acceptance results.

This is **bounded candidate MIL evidence, not certification of arbitrary decision models or promotion into the full pipeline**. The benchmark-only step is 10 ms and expected workbook outputs are unchanged. Descriptive Trace labels are source labels, not verified requirement links. Multiple enabled transitions hold mode and invalidate the subsequent workbook trajectory; the dedicated overlap case verifies that policy separately. Reference access remains gated on candidate/evidence freeze, and no equivalence to the existing implementation is claimed from this replay alone. AUTOSAR, code generation and SIL remain outside scope.

## Inputs and current component limitations

Prepare inputs in the approved source checkout **before** creating a run. Existing uncommitted changes are included in the isolated snapshot, so review both staged and unstaged changes; a run is not necessarily a clean committed release.

| Input | Location and current contract |
|---|---|
| Project/stage policy | [`pipeline/pipeline_config.json`](../pipeline/pipeline_config.json), `RASP.prj`, existing native entrypoints; configuration selects the primary requirement source and naming policy. |
| Requirement source | [`requirements/requirements.txt`](../requirements/requirements.txt), UTF-8 text selected by `requirementsSources.primary`. The pilot parser requires the literal block marker `Created on H84X System Engineering` and a preceding title line. This is not a generic CSV/ReqIF/Codebeamer importer. |
| Model specification | [`model/spec/model_spec.json`](../model/spec/model_spec.json): template/spec version, model name, interface/types, parameters, components in dependency order and requirement mappings. Stage 4 consumes this structured specification rather than inferring a complete algorithm from prose. |
| AUTOSAR specification | [`autosar/mappings/autosar_spec.json`](../autosar/mappings/autosar_spec.json): Classic schema R22-11, component, runnables/events, port/interface/data-element mappings, implicit access and calibration parameters. |
| Filled test cases | `tests/test_cases.xlsx`, developer-owned workbook. Format is documented below and in [`tests/README.md`](../tests/README.md). Generated MAT/Test Manager files are downstream outputs, not substitutes for filled cases. |
| Check/review policies | Existing files under `checks/`, including `checks/code_generation/approved_findings.json` and `checks/sil/mil_sil_tolerances.json`. These are reviewed policies, not values an agent may loosen to obtain a pass. |

### Requirements and model behavior

Stage 1 assigns `REQ-<SYSTEM>-<NNN>` from block ordinals (currently system tag `DTC`). Blocks without `shall`, `should` or `must` are preserved in `component_descriptions.json` as context, not imported as normative requirements. Priority defaults to Medium; SafetyLevel is blank when absent. Review these defaults, rather than assuming safety classification has been inferred. Reordering/deleting blocks can change IDs, even though IDs remain unique within a run. The pilot has two normative requirements, `REQ-DTC-002` and `REQ-DTC-003`.

Stage 2 creates/updates `requirements/project_requirements.slreqx`; Stage 3 analyzes quality/change against `requirements/requirements_baseline.json`. The native content hash covers `Title + "|" + Description`, not every metadata/context field. Hash-based delta and requirement coverage are not semantic safety approval.

The Stage 4 validator currently supports component kinds **`any_equal`, `all_not_equal`, `consecutive_counter`, `valid_invalid_chart`**, and scalar types boolean, uint8/16/32, int8/16/32, single and double. Supported types in a validator are not a promise of end-to-end support for arbitrary interfaces, dimensions or algorithms. All active requirements must be mapped; missing/unknown references block validation. The implemented pilot uses five uint8 `IP_*` inputs, one boolean `IACCM_bDtcDrvrSelnInvld` output, two uint8 calibration parameters and a debounce/VALID–INVALID Stateflow behavior. Debounce counts execution cycles; the component-description `debounce_cycle_time` note is not modeled as separate timing logic. Input physical ranges and an ECU task rate remain assumptions.

Adopting another component requires human-reviewed source-format adaptation (if necessary), model algorithm/specification and builder support, AUTOSAR mappings, check policies and meaningful test coverage. Renaming this pilot's requirement text or adding a new spreadsheet is not sufficient. Do not ask agents to silently guess timing, interfaces, calibration or functional logic.

### Workbook contract

Use sheets named `Scenario_<n>` in Simulink Test Excel scenario layout:

| Row(s) | Required content |
|---|---|
| 1 | Group headers `Test Line`, `Trace`, `Repeat`, `Notes`, `Inputs` (merged), `Expected Outputs`. |
| 2 | The four fixed column names followed by exact model signal names. |
| 3–8 | `Type`, `Source` (`Input` / `Expected Output`), `PortIndex`, `Interpolation` (`zoh`), `Unit`, `Reserved`. |
| 9 onward | Filled test lines in execution order. |

`Trace` is the test ID `TC-<REQ-ID>-<NN>` (for example `TC-REQ-DTC-002-01`), encoding its requirement. `Repeat` holds a line for a number of base-rate cycles (currently 0.01 s each). `Notes` begins with `Functional:`, `Boundary:`, `Robustness:`, `Regression:` or `Other:`. Values must satisfy model port types (pilot uint8 0–255, boolean 0/1) and signal/port ordering. Lines form a continuous timeline; expected output is checked on the **last cycle** of each line, not independently resetting the model per row.

Stage 8 validates schema, values, IDs and coverage; Stage 9 converts normalized data to `tests/test_data/Scenario_1_inputs.mat` and creates `DtcHarness` plus `iacc_dtc_manager_tests.mldatx`. The validated pilot uses one scenario with 27 cases. Do not assume arbitrary multi-scenario workbook arrangements are already validated end to end. Test Manager does not directly execute the scenario-style workbook; do not hand-edit its generated Dataset to hide input-validation failures. See [test data](../tests/test_data/README.md) and [Test Manager](../tests/test_manager/README.md).

## VS Code discovery and agent selection

1. Open the **repository root** as the workspace, so `.github/agents/*.agent.md` and relative `agents/` paths are available.
2. In Copilot Chat, use the custom-agent picker to select **`rasp-supervisor`** for a full run, cross-stage coordination or company onboarding. Repo definitions have YAML `name`, `description`, `tools`, ownership instructions and `user-invocable: true`.
3. Select a specialist only for its owned stage range or evidence diagnosis. Inspect its actual tool availability in the chosen harness, including server `matlab` where configured. The intended supervisor coordinates ten specialist roles; selecting a role does not itself execute or delegate a stage. Current documented engineering execution uses the same deterministic supervisor.
4. Use **Chat: Open Customizations → Agents** to confirm the eleven RASP definitions are discovered without file errors; inspect their source locations to distinguish workspace definitions from similarly named user/profile/plugin agents. If missing, confirm the repository root is open, custom agents are supported/enabled by the client and organization, files have intact frontmatter, and reload the window.
5. Verify MCP separately through **MCP Servers**, then perform a plan-only supervisor request and inspect any actual specialist/tool activity. Neither picker visibility nor a printed stage-owner table proves delegation or MATLAB execution.

### Models, delegation and harness compatibility

Use a model available under the organization's permitted provider/account. Select the supervisor in the **Agent** dropdown and choose the intended model in the chat model control. Optional agent `model` preferences may specify an ordered list of available alternatives; when omitted, the current selected model is used according to the harness. Required model policies, reasoning settings and specialist inheritance vary by client/harness. Do not assume that choosing a parent model pins all specialists, or that a model name on another workstation is available locally. Inspect the running session/tool activity when verifying the model actually used.

Workspace `.github/agents` definitions are discovery inputs, not a VS Code extension or authenticated deployment. Current [VS Code agent reference](https://code.visualstudio.com/docs/agents/reference/custom-agent-file-reference) distinguishes Local and Copilot frontmatter/tool behavior: Local's `agents` allowlist and handoffs must not be treated as portable Copilot enforcement. Use the effective harness's supported delegation/tool configuration; prompts and allowlists are not an OS sandbox. Manual picker selection and observed subagent invocation are different actions, and a deterministic native stage result is not evidence that an LLM specialist ran.

This repository provides definitions, not a VS Code extension installation or centralized agent deployment. Distributing the repository makes the definitions available to compatible clients; it does not override company policy, authenticate approvers or guarantee discovery in every client. A live supervisor plan smoke test invoked the requirements specialist; complete live invocation of all specialists and VS Code picker discovery have not been certified. The deterministic pipeline verification below is distinct from that client behavior.

## Safe prompts and operator commands

Use fresh run IDs (letters, numbers, `_`, `-`, at most 80 characters). Prompts must state whether they authorize **planning**, **isolated execution**, **read-only diagnosis**, or a separately reviewed correction. A request JSON/schema is an interface record; the CLI takes positional arguments, not a JSON file.

**Plan only — select `rasp-supervisor`:**

> Read agents/README.md and stage_contracts.json. Plan COMPANY-DTC-001 Stages 0–13 using the deterministic supervisor. Show prerequisites, input paths, stage owners and unresolved assumptions. Do not execute MATLAB, change inputs/models, start a server, or promote outputs. Stop after the plan.

```bash
# From the repository root; no MATLAB stage execution.
bash agents/runtime/supervise.sh plan COMPANY-DTC-001 0 13
```

`plan` prints contracts and ensures the run-root directory exists; it does not clone a workspace or issue an approval-bound dashboard plan.

**Execute only after input/plan review — select `rasp-supervisor`:**

> I authorize a new isolated run COMPANY-DTC-001 of Stages 0–13 on the reviewed current checkout. Show the plan, then run via agents/runtime/supervise.sh with zero retries and complete MIL/SIL regression. Do not modify approved source, apply corrections, alter tests/tolerances, commit, publish remotely or deploy to an ECU. Report every gate, warning, rollback and local delivery path.

```bash
bash agents/runtime/supervise.sh run COMPANY-DTC-001 0 13
```

This direct CLI is **unbound** execution; human authorization in a conversation is not the dashboard's persisted fingerprint/approval contract. To require that contract, use the frozen dashboard workflow rather than inventing `RASP_AGENT_BINDING_FILE` or substituting a plain CLI plan.

**Specialist example — select `rasp-test`:**

> Plan COMPANY-TEST-001 Stages 8–9 only. Explain which predecessor gates would be imported and their hashes. Do not execute until separately authorized; do not claim imported stages were rerun or MIL/SIL passed.

```bash
bash agents/runtime/supervise.sh plan COMPANY-TEST-001 8 9
# Only after separate approval; imports acceptable existing Stage 0–7 gates.
bash agents/runtime/supervise.sh run COMPANY-TEST-001 8 9
```

**Read-only failure review — select the owning specialist or supervisor:**

> Review COMPANY-DTC-001 Stage 6 status, failed gate, bounded log tail and checkpoint metadata without changing files or running MATLAB. Separate process failure from native validation failure. Propose any correction with affected files/hashes and required human approval. Do not patch ARXML, weaken a gate, retry or promote artifacts.

```bash
# Default path for this checkout; adjust only to an operator-approved run root.
RUN_DIR=../RASP_agent_runs/COMPANY-DTC-001
cat "$RUN_DIR/status.json" "$RUN_DIR/request.json"
cat "$RUN_DIR/stage-6-result.json"
tail -n 80 "$RUN_DIR/stage-6-attempt-0.log"
```

**Resume an eligible unchanged/interrupted checkpoint:**

> Resume COMPANY-DTC-001 only if its original checkpoint is eligible and no worker is active. Use the persisted request and supervisor hash checks; do not overlay current source or alter failed-stage evidence. If blocked, stop and explain why a new reviewed run is needed.

```bash
bash agents/runtime/supervise.sh resume COMPANY-DTC-001
```

Resume is not a correction mechanism, a fresh source snapshot or a way around exhausted attempts. Do not run native entrypoints directly in approved source as an agent workaround: although stage READMEs show development entrypoints, those commands bypass orchestration isolation/checkpoint policy.

## Stage inventory

The executable [contracts](stage_contracts.json) are authoritative for paths and owners. Each row runs in order, with accepted predecessor gates; no specialist may reorder or run stages concurrently within one run.

| Stage | Agent picker name | Native entrypoint under `pipeline/` | Main purpose / persisted gate |
|---|---|---|---|
| 0 | `rasp-requirements` | `stage0_project_initialization/validate_stage0.m` | Validate existing project/products/config/Git; `reports/stage0_initial_project_report.md`. |
| 1 | `rasp-requirements` | `stage1_requirements_ingestion/ingest_requirements.m` | Normalize pilot requirement source/context and manifest; `reports/stage1_requirements_ingestion_report.md`. |
| 2 | `rasp-requirements` | `stage2_requirements_management/create_update_requirements_set.m` | Create/update Requirements Toolbox set; `reports/stage2_requirements_import_report.md`. |
| 3 | `rasp-requirements` | `stage3_quality_and_change_analysis/analyze_requirements.m` | Quality/change/baseline analysis; `reports/stage3_requirements_quality_report.md`. |
| 4 | `rasp-model-generation` | `stage4_model_creation/generate_model.m` | Template/spec-driven Simulink/Stateflow model/dictionary and links; `artifacts/stage4/stage4_status.json`. |
| 5 | `rasp-traceability` | `stage5_traceability_validation/check_traceability.m` | Requirement/model link integrity; `artifacts/stage5/traceability_status.json`. |
| 6 | `rasp-autosar` | `stage6_autosar_configuration/configure_autosar.m` | Native component/port/runnable/event mapping and ARXML validation; `artifacts/stage6/stage6_status.json`. |
| 7 | `rasp-model-advisor` | `stage7_model_advisor_checks/run_model_advisor_checks.m` | Mandatory/approved Advisor/project checks; `artifacts/stage7/stage7_status.json`. |
| 8 | `rasp-test` | `stage8_test_input_validation/run_test_input_validation.m` | Workbook schema/value/trace/coverage validation and normalization; `artifacts/stage8/stage8_status.json`. |
| 9 | `rasp-test` | `stage9_test_suite_and_harness/run_test_suite_creation.m` | Dataset, harness and linked Test Manager cases; `artifacts/stage9/stage9_status.json`. |
| 10 | `rasp-mil` | `stage10_model_in_the_loop_testing/run_mil_testing.m` | Complete MIL suite and reference logs/coverage; `artifacts/stage10/stage10_status.json`. |
| 11 | `rasp-code-generation` | `stage11_autosar_c_code_generation/run_code_generation.m` | AUTOSAR C/headers/ARXML, strict compile/static analysis/manifest; `artifacts/stage11/stage11_status.json`. |
| 12 | `rasp-sil` | `stage12_software_in_the_loop_testing/run_sil_testing.m` | Complete SIL plus independent MIL/SIL equivalence and integrity; `artifacts/stage12/stage12_status.json`. |
| 13 | `rasp-reporting` | `stage13_final_reporting_and_artifact_packaging/run_final_packaging.sh` | Validate upstream evidence, consolidated reports, verified local archive; `artifacts/stage13/stage13_status.json`. |

## Shared artifacts, not magical memory

Agent conversations are not authoritative shared state. Every specialist reads the same versioned contracts and **persisted files for the specific run**. Another agent/session cannot safely infer success from earlier chat text, a report in approved source or a similarly named run.

- In `workspace/requirements/`: normalized JSON/XLSX, source manifest, component descriptions, `.slreqx`, baseline and impact analysis.
- In `workspace/model/`, `workspace/autosar/`: template/spec-driven generated model and dictionary, trace links, AUTOSAR model, exported ARXML and harnesses. Keep required generated model/dictionary and harness directories on the MATLAB path when inspecting manually.
- In `workspace/artifacts/stage<N>/` and `workspace/reports/`: native gate, check findings, metrics and reports. Early Stages 0–3 are report-gated, not interchangeable JSON gates.
- In `workspace/tests/`: normalized inputs, generated Test Manager files/links, MIL/SIL `.mldatx` and reference logs/results.
- In `workspace/generated_code/<model folder>/`: `source/`, `include/`, `arxml/`, `coder_report/`, `rte_stub/`, `static_analysis/`, build log and `code_generation_manifest.json` ([layout](../generated_code/README.md)).
- Outside the workspace, in the run directory: request/status, copied contracts, original source hashes/HEAD, per-stage result/log/failed evidence, checkpoints and local `publication/`. Bound runs additionally preserve approval, comparison baseline and fresh-impact provenance.

Use the run ID, selected stage range, attempt and gate SHA-256 as the handoff identifiers. Specialists output the persisted [result schema](schemas/result.schema.json); the dashboard's [common output schema](schemas/stage-output.schema.json) is a read-only presentation adapter, not a replacement native gate.

## Execution

```bash
bash agents/runtime/supervise.sh plan AGENT-RUN-001 0 13
bash agents/runtime/supervise.sh run AGENT-RUN-001 0 13
bash agents/runtime/supervise.sh resume AGENT-RUN-001
```

`plan` prints contracts without MATLAB execution. `run` creates a local Git clone and overlays existing tracked/nonignored working-tree files, including actual local LFS contents and tracked deletions. No remote download is performed. The snapshot retains uncommitted work; this is not a clean committed release. Stage 0 validates the existing project initialized by the original pipeline. Each subsequent stage uses its original entrypoint; model algorithms are not reimplemented.

Runs default to the sibling `RASP_agent_runs/RUN_ID` directory. `RASP_AGENT_RUNS_DIR` may select another directory outside the source repository. `RASP_MATLAB_BIN` selects an executable (default `/usr/local/MATLAB/R2024b/bin/matlab`); it is a trusted operator setting, not an agent-supplied arbitrary runner. MATLAB stages require the same products/licenses as the original pipeline. Git, Git LFS, Bash, jq, flock, timeout, tar, find, sha256sum and standard GNU utilities must already be available.

A partial range explicitly imports and hashes existing predecessor gates. It does **not** rerun or independently certify their entire historical payload; original stage runners retain their detailed input/hash checks. For full current-source verification start at stage 0. MIL is always `ALL` for orchestrated execution.

## Gates, checkpoints and rollback

- Stages run serially under a per-run lock. Batch execution has a 1,800-second process timeout and a 30-second forced-kill fallback after TERM; MCP timeout/interruption instead follows the receipt-bound `UNCERTAIN` policy above, not batch forced-kill recovery. MATLAB logs contain `RASP_STAGE_ENTER` / `RASP_STAGE_EXIT` markers to distinguish entrypoint execution from startup/exit stalls. `GIT_PAGER=cat` and `PAGER=cat` are exported so Git commands inside MATLAB cannot block on an interactive pager; full-run testing exposed this at Stage 1's source revision lookup.
- The current gate is deleted before execution: stale success cannot pass. Both process exit and fresh report/JSON status must pass; detailed traceability, Advisor, MIL, codegen, SIL and publication metrics are additionally checked.
- Each attempt has a persistent log and stage result. Failed gate evidence is retained outside the workspace.
- Before each stage the workspace (excluding Git metadata) is snapshotted. Quiescent failure restores that snapshot; the approved source repository is never rolled back or overwritten. Batch interruption follows eligible resume recovery. MCP uncertainty preserves the workspace/snapshot until a validated late receipt proves quiescence; it must not trigger premature rollback/retry.
- File checksums and Git HEAD validate the checkpoint on resume; copied contracts are hash-protected. Extra/changed/deleted workspace files block resume. Ignored Simulink cache files are excluded from checkpoint hashing. Source changes after run creation do not alter the isolated snapshot.
- Failed stages cannot be retried indefinitely through resume. Default retries are zero. An operator may explicitly set `RASP_AGENT_RETRIES=1` **before creating a run** for one infrastructure/regeneration retry; the request persists that limit. Exhausted failure requires review and a new run.
- Stage 13 publishes only into the run's local `publication` directory. Successful output remains isolated; promoting it into the approved repository is a separate human-approved operation.

The [request](schemas/request.schema.json), [stage result](schemas/result.schema.json) and [correction record](schemas/correction.schema.json) schemas describe interfaces. The CLI enforces request ranges, run ID format/length and retry limits; stage output validation uses jq predicates rather than a third-party JSON Schema validator. Run status distinguishes PREPARING, RUNNING, BLOCKED, FAILED and COMPLETED; stage outcomes are PASSED, WARNING and FAILED. COMPLETED covers only the selected stage range.

## Bound change-driven runs

The optional [localhost dashboard](../orchestration/README.md) invokes the **deterministic Bash supervisor, not the VS Code AI agents**. Viewing plans/runs/evidence does not start MATLAB; submitting a job does. Its worker exit, persisted supervisor outcome, native stage gate and human warning acknowledgement are separate facts.

For operators who choose this interface, the documented commands are `npm --prefix orchestration start` and `npm --prefix orchestration test`; no dependency installation is needed. Open `http://127.0.0.1:8787` (not `localhost`). The server is loopback-only with same-origin/session-token mutation protection, not a company-wide authenticated service. Do not expose it through a tunnel/proxy. One worker per server and a server lock prevent competing dashboard jobs; there is no cancellation UI. Wait for workers to finish before normal shutdown. This guide does not require launching it to plan or inspect the repository.

The [dashboard approval workflow](../orchestration/README.md#approved-change-driven-execution) can supply a server-controlled `RASP_AGENT_BINDING_FILE` for a **new** full Stages 0–13 run. Node.js 18 is required for this optional path. Manual CLI runs and legacy resumes do not acquire approval claims.

### Approval sequence and limits

1. Choose a comparison run and source-change/release policy. Requirement text byte changes conservatively propose all fourteen stages. A release request requires full regression even if source text is unchanged. Unchanged text alone does not approve a release, model/config/toolchain change or selective rerun.
2. Freeze an execution plan (`POST /api/execution-plans`, `{baselineRunId, release}`); review its issued ID/fingerprint, source snapshot, baseline and full scope. Polling previews are advisory, not frozen approvals.
3. Submit a **new** run ID with the issued `planId`, `planFingerprint` and approval decision **`EXECUTE_ISOLATED_ONLY`** through the dashboard workflow. The server derives Stages 0–13, rather than accepting a client-selected reduced range. The reviewer/operator identifier is self-declared, not enterprise-authenticated identity.
4. The server rechecks source and baseline, consumes the plan exclusively, and seals the execution binding. Stale/unavailable/mismatched/replayed plans are rejected; even a launch failure consumes the plan. If submission outcome is unknown, inspect that run first; do not blindly submit again.
5. Treat execution approval, semantic/functional-change approval, warning disposition and final artifact promotion as **different decisions**. No one action grants the others.

Candidate affected IDs/components/tests initially come from baseline inventories; they are advisory, not current validated traces. Exact IDs remain unresolved until native ingestion/analysis. The implemented workflow does not skip unaffected stages or automatically execute only affected tests.

Bound execution seals the full fingerprinted plan, validates copied source bytes/HEAD/contracts/deletions/executable modes before any stage, then explicitly provisions the approval-bound comparison baseline. Immutable baseline/binding evidence and provisioning hashes remain outside the workspace; native Stage 3 may overwrite only the working baseline. Fresh Stage 0–3 artifacts are captured separately and independently validated by the dashboard. Baseline availability is not fresh impact verification.

Bound runs allow no automatic retries. Resume validates persisted binding/baseline hashes and workspace content/mode/link checkpoints, reuses original comparison input, and does not overlay or reseed live source. Stale preparation executes no stage; a new approved plan/run is required. Functional edits and promotion remain separate human decisions.

For fresh analysis, `GET /api/runs/RUN_ID/fresh-impact` returns VERIFIED or BLOCKED using a bound comparison baseline, accepted newly executed Stage 0–3 gate/result hashes, run-owned captured artifacts and a checksummed producer receipt. It recomputes content hashes/delta classifications and includes deletions in normalized changed IDs. `comparisonBaselineAvailable` means the baseline was provisioned; it does not mean `freshImpactAvailable` is true. Historical or unbound runs may have fourteen verified stage outputs while this newer freshness contract remains BLOCKED. Fresh impact still requires full regression and never authorizes selective skipping or semantic changes.

## Correction policy and boundaries

No automatic correction rules are approved or enabled. Missing links, naming cleanup, harness/report regeneration, approved Advisor fixes and test organization are **candidates**, not authority to edit. Any correction needs a proposal with before/after hashes, reason, agent, approver, checks, tests and final status. Functional logic, requirements interpretation, timing, numerical algorithms, AUTOSAR interface changes, safety/calibration behavior and MIL/SIL mismatches always require human approval. Never weaken a gate or tolerance to obtain success.

A safe model-correction workflow is: diagnose the preserved failed attempt read-only; propose exact source/spec/model changes and affected checks/tests; obtain the appropriate functional/interface owner approval; record the review using [correction.schema.json](schemas/correction.schema.json); make only the authorized source change and create a **new** isolated verification run. The record requires run, stage, agent, reason, approver, before/after SHA-256, checks, tests and final status (including PROPOSED/REJECTED where applicable). There is no automatic correction-record writer or repair loop implied by the schema. Do not edit generated C/ARXML to bypass native generation/validation or mutate an old checkpoint to inject a repair. A regeneration proposal still needs approval; promotion requires a separate release decision.

Custom agent tool lists and prompts restrict behavior, but are **not an OS security sandbox**. Isolation protects the source from ordinary stage writes, not malicious code running with the user's filesystem permissions. Existing runners/configuration and `RASP_MATLAB_BIN` are trusted. The executable supervisor runs deterministic stages, not an LLM or autonomous repair loop. A localhost-only Section 7 [dashboard and controlled job API](../orchestration/README.md) now wraps this executable. n8n, remote access and production deployment remain separate work. A live supervisor-agent plan smoke test successfully invoked `rasp-requirements` for stages 0–3; VS Code picker discovery and the other nine live specialist invocations have not been verified.

## Warnings and review

`PASSED` and `WARNING` can advance only when the native gate and supervisor checks accept them; `FAILED`, mandatory errors, missing traces/tests or MIL/SIL differences stop execution. **WARNING does not mean failure was suppressed or the release is unconditionally approved.** Review the specific finding, assumption, source and check ID.

Pipeline findings include unresolved timing/type/interface assumptions, documented Advisor dispositions, approved analyzer findings and unavailable Polyspace. Keep these visible in the native status, dashboard overview and consolidated warning/exception report. Host SIL/RTE-stub delivery boundaries also remain visible, but are not themselves a failed configured check.

### Actionable warnings, information and limitations

Newly generated evidence separates three categories:

- **`warnings`**: detected problems and unresolved engineering assumptions. These produce `WARNING` unless errors already require `FAILED`.
- **`information`**: explicit operating policies and selected configuration, including ALL-scope execution, temporary builds, comparison rules and the declared host-validation profile. These do not increase warning severity.
- **`limitations`**: prominent delivery boundaries, including host-only validation and stub RTE/BSW. These do not imply production integration or ECU qualification, even when every configured check is `PASSED`.

Errors take precedence over warnings; only the absence of both allows `PASSED`. Stages 7–10 no longer turn ordinary operating policies into warnings. Stage 11 still warns about the saved hardware placeholder, unspecified project coding standard and unavailable Polyspace. Stage 4 signal ranges/types, rate and debounce semantics, and Stage 6 AUTOSAR/interface/calibration assumptions remain unresolved: changing labels does not accept them.

Stage 12 reads [host_validation_profile.json](../checks/sil/host_validation_profile.json), which explicitly selects Linux x86-64 **HOST_SIL**, in memory only. It does not modify or approve the saved production hardware target. Missing profiles retain the legacy host configuration with an explicit warning; malformed or unsupported profiles fail. The shared reference helper supplies the Dataset directly rather than introducing a global `ds` variable. Remaining non-plugin runtime warning titles are captured into native actionable warnings; full captured diagnostics remain in the build log.

Stage 13 retains upstream warnings and actual dirty-source provenance in its decision and manifest. Operating information and host-only delivery limits appear in separate report sections instead of unconditional packaging warnings. Packaging source edits are included in provenance; only Stage 13 generated outputs are excluded from its dirty-source listing.

The dashboard evidence panel shows separate category counts and full text in the common output. Information/limitations are exposed as trusted metadata only when the existing decision/hash integrity checks pass. Historical evidence lacking these additive fields defaults to empty arrays; historical statuses, gate hashes, acknowledgements and packages are not reclassified or rewritten.

### Exact unrelated-plugin allowlist

Codebeamer/add-on integration is intentionally unused here. The shared [plugin-warning-policy.json](runtime/plugin-warning-policy.json) excludes only a **matching two-line diagnostic pair** for either `intland_codebeamer_rmi` or `codebeamer_rmi`:

```text
Warning: Failed to register requirement link type "intland_codebeamer_rmi".
Error message: Unable to resolve the name 'linktypes.intland_codebeamer_rmi'.
```

The second allowed pair substitutes `codebeamer_rmi` in **both** lines. The anchored policy requires the registration warning followed by its matching unresolved `linktypes` diagnostic; a registration warning by itself, a different/mismatched diagnostic or an unrelated Codebeamer model warning remains visible. Required-link failures and all genuine model, traceability, AUTOSAR, compiler and test warnings/errors remain visible. There is **no global warning disable**, generic product-name suppression or weakened gate.

[filter-plugin-warnings.mjs](runtime/filter-plugin-warnings.mjs) applies that policy as a Node streaming filter to every **new MATLAB supervisor log**, including legacy/unbound runs. The native MATLAB [filter_unrelated_plugin_warnings.m](../pipeline/stage6_autosar_configuration/filter_unrelated_plugin_warnings.m) reads the same policy at captured-output sites in Stages **6, 7, 11 and 12**, so only the allowlisted plugin pairs are removed from those captured outputs before reporting/evaluation. The dashboard consumes the resulting native evidence; it does not independently hide broad classes of pipeline warnings.

New supervisor logs are therefore filtered diagnostic evidence, not byte-for-byte raw MATLAB console transcripts. Other diagnostics remain available for investigation; compare logs with the native gate before attributing a failure. This change does **not** rewrite historical logs, native gates, warning acknowledgements or published packages. The historical nine WARNING stages retain their documented model/toolchain assumptions: filtering does not retroactively make the pilot all PASSED or verify corrected regeneration.

The dashboard acknowledgement records an operator/team identifier and note against the exact executed WARNING **gate SHA-256**. It never changes status, removes a warning, changes tolerance/coverage, approves a correction or promotes output. A changed gate makes the acknowledgement stale; old records remain auditable and are not silently replaced. Inherited gates are not eligible executed-warning evidence.

The common output adapter labels accepted executed gates **VERIFIED** only when persisted result and native gate decision/hash agree. `NOT_EXECUTED` covers missing/inherited execution; `INVALID_EVIDENCE` covers missing/changed/contradictory authoritative evidence. A failed execution remains FAILED after rollback, even if rollback restored an older passing gate. Missing timestamps remain unrecorded, not invented. `nextStage` is informational, never an execution authorization.

## Evidence and local delivery acceptance

Read the run's `status.json`, `request.json`, `stage-<N>-result.json` and native gates together. The run root defaults to the sibling `../RASP_agent_runs`, with each `RUN_ID` containing `workspace/` and `publication/`. `COMPLETED` means the **selected range** completed; a Stage 13-only run does not reverify Stages 0–12. A complete current-source verification starts at Stage 0.

[Stage 13](../pipeline/stage13_final_reporting_and_artifact_packaging/README.md) validates upstream reports/statuses and model/code/source hashes before packaging. It consolidates execution, warning/exception and auto-correction reports; records revision plus working-tree changes, test/trace metrics and payload SHA-256/size. The manifest excludes itself to avoid circular hashes; its checksum is in Stage 13 status. The archive is deterministically ordered with normalized timestamps/ownership/gzip metadata, extracted and every payload checksum verified before local publication. An unchanged manifest identity must produce a byte-identical archive. Generated code timestamps can still produce different identities on regeneration; reproducible packaging is not necessarily byte-identical fresh code generation.

The first-party tracked/nonignored inventory supplies the archive, including agent definitions/runtime/schemas. Third-party toolkit trees, ignored caches and `sample.xlsx` are excluded. Actual locally materialized LFS bytes are packaged. This exclusion is not proof every dependency or company-owned input has been reviewed for distribution; review the manifest and organization retention policy before external delivery.

A team acceptance checklist:

- Confirm the exact run, source HEAD **and working-tree snapshot**, selected range, original contracts, toolchain assumptions and any execution binding; do not rely on the run ID alone.
- Require accepted newly executed gates for the intended scope, zero mandatory failures, complete requirement/model/test traces and full release MIL/SIL coverage. Inspect metrics and reference comparisons, not merely green worker state.
- Review every pipeline WARNING and record its disposition. Confirm approved findings/tolerances existed under the team's change-control process; no automatic corrections are enabled.
- Inspect generated C entrypoints/implicit port access and ARXML component/port/event/runnable-symbol consistency using evidence produced by the **same** run. Do not substitute new source checks for an older published payload.
- Verify `checksumsVerified`/`published` in Stage 13, the manifest identity/checksum and delivered archive checksum. Preserve the archive, manifest, native reports/results, relevant approval/review records and failed-attempt evidence under company retention/access rules.
- Promote/copy a reviewed delivery only through a separately authorized release action. Checksums establish byte identity, not authenticated authorship, digital signing, semantic correctness or ECU qualification.

For bounded diagnosis, read exact stage reports and short log tails first. Dashboard stage evidence/download endpoints expose safe discovered files and archive checksums; they do not render arbitrary report HTML inline or permit traversal. Do not modify archived evidence to match current implementation.

## Team onboarding and troubleshooting

### Onboarding sequence

1. Assign an input/specification owner, execution operator, warning/correction reviewer and release owner. Company procedures must establish authorization; the local prototype does not supply identity or separation-of-duties enforcement.
2. Review [the original pipeline specification](../Script.md), this guide, native stage contracts and component assumptions. Approve use of the current pilot or explicitly budget adaptation for a new component.
3. Prepare the configured R2024b installation/licenses, GNU tools, gcc/clang-tidy/build toolchain and complete local/LFS checkout. Review input changes and ensure test workbooks and model/AUTOSAR mappings agree.
4. Start with a **plan-only** supervisor prompt/CLI and inspect the fourteen owners/gates. Client discovery can be tested without model execution.
5. Obtain explicit execution approval. Choose an unbound reviewed manual run or the frozen dashboard binding workflow according to company policy. Use a new run ID and zero retries by default.
6. Monitor persistent outcomes/evidence; allow native gate policy to stop errors. Review warnings and any proposed semantic correction separately. Never repair approved source while pretending an existing isolated checkpoint changed with it.
7. Accept the checked local package only after evidence review. Retain the historical verification scope and distinguish new source changes from newly verified deliveries. ECU integration belongs to a downstream process.

### Troubleshooting table

| Symptom | Safe diagnosis/action |
|---|---|
| Agents absent or wrong ownership | Open repository root; check `.github/agents`, frontmatter and compatible Copilot custom-agent settings; reload window and confirm repo definition. Use CLI planning if client discovery is unavailable, without claiming specialist invocation was tested. |
| Missing project, product/license or LFS assets | Review Stage 0 report/product list and local assets. Installed products do not guarantee checkout availability. Correct environment/inputs through the owner and create a new reviewed snapshot; agents do not install products automatically. |
| `No ... markers found` / wrong requirement IDs | The parser expects the pilot text export marker/title layout; review block ordinals/context exclusions. Human-reviewed parser/spec/test adaptation is required for another source format. |
| Workbook Stage 8 failure | Check exact signal names/types/port indexes, eight header rows, Trace IDs, Repeat and Notes prefixes; fix developer inputs under review, not generated MAT/Test Manager output. |
| Partial run BLOCKED before first stage | An imported predecessor gate is absent/failed or native predecessor hashes are inconsistent. Use a full new Stage 0–13 run to obtain current evidence; do not fabricate a passing gate. |
| Compiler/analyzer/SIL build failure | Inspect Stage 11 build/analysis and Stage 12 diagnostics for gcc/clang-tidy/toolchain, license and stub dependencies. Host overrides/stubs are assumptions, not target deployment fixes. |
| Missing InitEvent in a historical ARXML archive | Historical packages are immutable evidence. The source correction requires a newly authorized isolated full run before corrected delivery can be claimed. Do not hand-edit ARXML or relabel the historical verification. |
| WARNING tiles despite passing tests | Read exact native warnings and their assumptions; distinguish narrow unrelated integration-plugin diagnostics from genuine pipeline findings. Acknowledgement is a record, not remediation. |
| RUNNING/PREPARING but UI worker absent | Missing dashboard metadata does not prove interruption. Inspect lock/process tree, persistent status and bounded log tail. Dashboard ACTIVE/INTERRUPTED/UNKNOWN is derived from the run lock; do not remove locks or launch duplicate workers blindly. |
| MATLAB stall/timeout | Compare `RASP_STAGE_ENTER`/`RASP_STAGE_EXIT` with logs to distinguish startup, native entrypoint and shutdown. Timeout is 1,800 s plus 30 s kill fallback; pager variables are already set. Preserve evidence; do not treat a restored old gate as fresh success. |
| Resume hash/HEAD/contracts mismatch | Do not edit the isolated workspace, metadata or hashes to bypass integrity. Source changes belong in a new reviewed run; bound resumes reuse sealed baseline/inputs. |
| Failed stage cannot resume | Zero retries is default; exhausted failure needs human review/new run. One explicitly requested infrastructure/regeneration retry may be fixed at creation for unbound runs only; no functional retry repair is automatic. |
| Frozen approval returns 409 / launch failed | Plan is stale, mismatched, unavailable or consumed. Inspect submitted run if outcome is unknown; obtain a new frozen preview/approval, never replay it. |
| Fresh impact BLOCKED but stages VERIFIED | Fresh impact requires bound baseline and accepted new Stage 0–3 capture/receipt; old or unbound runs intentionally cannot prove this new freshness contract. Full regression remains required. |
| Need multi-user, remote, queue or ECU service | Those capabilities are not provided. Do not expose this loopback trusted-operator prototype as an enterprise service. Plan a separately reviewed implementation. |

## Verification and historical delivery scope

```bash
bash -n agents/runtime/supervise.sh agents/runtime/test_supervisor.sh
bash agents/runtime/test_supervisor.sh
bash agents/runtime/test_bound_supervisor.sh
node --test agents/runtime/filter-plugin-warnings.test.mjs
```

The [Node filter tests](runtime/filter-plugin-warnings.test.mjs) passed **6/6**, covering exact allowlisted pairs, preservation of other diagnostics, chunk boundaries, console wrappers and long lines. The [native MATLAB filter tests](../tests/filter_unrelated_plugin_warningsTest.m) and [AUTOSAR entrypoint/code-generation tests](../tests/validate_autosar_entrypointsTest.m) passed **22/22** (7 filtering tests and 15 entrypoint/code-generation tests). These focused MATLAB tests were separately approved; they do not regenerate component code or run MIL/SIL.

Both fake-supervisor regression suites above passed after the filtering change. The legacy suite verifies that plugin noise is excluded while a model warning containing Codebeamer remains visible, and that a genuine model error stays logged with its nonzero process exit code (`7`). The bound suite verifies isolated full-range execution and evidence/resume protections using a fake MATLAB executable. These fixture tests are distinct from the subsequently authorized real full regression documented below.

To rerun the focused MATLAB suites from the repository root:

```matlab
results = runtests({'tests/filter_unrelated_plugin_warningsTest.m', ...
    'tests/validate_autosar_entrypointsTest.m'});
assertSuccess(results);
```

The regression suite uses disposable local Git fixtures and a fake MATLAB executable; it covers plan, fresh success, resume, hash mismatch, stale/failed gates, rollback, bounded retry/exhaustion, lock, invalid input and predecessor blocking without model changes. Integration verification passed a real isolated Stage 0 and a real isolated Stage 13 with all imported predecessor gates; packaging included the eleven agent definitions, runtime and schemas. Resume passed for the packaging checkpoint. Subsequent full integration run `AGENT-FULL-20261020-03` executed all stages 0–13 successfully after fixing the Stage 1 interactive Git pager stall. Stages 0–3 and 5 passed; the others retained documented WARNING outcomes. MIL and SIL each passed 27/27 tests, with 2/2 requirements verified and 81 equivalent cycles across eight signals. Stage 13 published 713 checksummed artifacts; archive checksum, all fourteen saved gate hashes and completed-run resume were verified. No retries or rollbacks occurred in this successful run. This verifies deterministic execution, not actual LLM specialist invocation or VS Code picker discovery (which requires the client).

The later approval-bound historical pilot **`APPROVED-FULL-20261103-01`** has all fourteen common stage outputs **VERIFIED**: **five PASSED, nine WARNING**. MIL passed **27/27**, SIL passed **27/27**; the independent comparison covered **81 cycles across eight signals with zero differences**. These numbers describe that run's accepted persisted evidence and host assumptions, not a blanket certification of every subsequent source change.

**Historical delivery distinction:** `APPROVED-FULL-20261103-01` still lacks the ARXML **InitEvent** and remains unchanged. The user initially declined regeneration, then separately authorized a new isolated full regression on 2026-11-04. The corrected delivery is **`APPROVED-FULL-20261104-01`**, not a rewritten historical archive.

The new approval-bound run executed all Stages **0–13** serially with **14 VERIFIED outputs** (**five PASSED, nine WARNING**), zero native errors, and no retries, corrections or rollback. Independent verification confirmed the exact InitEvent → `iacc_dtc_manager_Init` mapping and the 0.01 s TimingEvent → `iacc_dtc_manager_Step` mapping in both Stage 6 and Stage 11 ARXML, matching C function definitions, and retained implicit RTE access. The component inventory contains one C source, three headers and four ARXML files; host stubs are separate. MIL and SIL each passed **27/27**, verified **2/2 requirements**, and matched **eight signals over 81 cycles with zero differing signals**. Model Advisor passed **22/22 checks**; gcc emitted zero warnings and fallback static analysis found zero findings. Polyspace remains unavailable.

The new [execution summary](../../RASP_agent_runs/APPROVED-FULL-20261104-01/workspace/reports/stage13_pipeline_execution_summary.md) and [local delivery archive](../../RASP_agent_runs/APPROVED-FULL-20261104-01/publication/rasp_APPROVED-FULL-20261104-01_3c240ec049bd.tar.gz) are persistent sibling-run artifacts on the executing workstation. Independent archive inspection verified **739/739 manifest entries**, with no missing, duplicate, unsafe or mismatched members. Archive SHA-256: `b2bd37bf04f1ada34a268a9ebcea18c15155cdc00ed8696b401e713a887f7ee6`. Delivery-manifest SHA-256: `3c240ec049bd82554372769e13d15151fbc590d997c251cbef174998aff4bafd`.

No allowlisted plugin registration blocks remain across the 23 new-run logs; genuine model/toolchain diagnostics remain visible. Warnings are **unaccepted** and still include scheduling/interface/calibration assumptions, hardware placeholders and host RTE/BSW limitations. This verifies the current pilot's deterministic isolated execution and corrected package, not arbitrary-component synthesis, actual LLM specialist execution of every stage, VS Code discovery or ECU qualification. No source promotion, warning acceptance, commit or remote publication occurred. Future source changes still require fresh approval and verification.

### Focused warning-remediation verification (current source)

The pipeline-owned remediation was checked with **18/18 Node tests** covering verified metadata, dashboard API behavior, the narrow plugin filter and disposable packaging. **73 distinct MATLAB cases** were verified across the initial batch and targeted reruns: status precedence, retained runtime warnings, host-profile validation, direct Dataset input, Stage 12 evaluation/output writing, early gate failures, Stage 11 singleton metadata, existing plugin/entrypoint coverage, and one disposable SIL replay. Initial test expectations for MATLAB's JSON error identifier, the pilot's single output, and the existing Stage 10/11 native failure-return behavior were corrected from observed execution; no production checks were weakened.

The SIL replay used an isolated copy of the existing pilot model for **11 cycles**, matched its output exactly against the existing MIL log, emitted neither the global-scope nor `existsInGlobalScope` warning, and verified unchanged saved source/copy model hashes. This is focused runtime validation of direct input provisioning, **not** a newly verified 27-case release suite or a full pipeline run. Build files and packaging fixtures were disposable; no live delivery or historical evidence was overwritten.

```bash
node --test orchestration/stage-output.test.mjs orchestration/server.test.mjs \
  agents/runtime/filter-plugin-warnings.test.mjs agents/runtime/final-packaging.test.mjs
```

```matlab
results = runtests({'tests/finalize_sil_diagnosticsTest.m', ...
    'tests/read_host_validation_profileTest.m', ...
    'tests/make_reference_simulation_inputTest.m', ...
    'tests/evaluate_sil_resultsTest.m', ...
    'tests/pipeline_missing_gateTest.m', ...
    'tests/reference_input_sil_replayTest.m', ...
    'tests/filter_unrelated_plugin_warningsTest.m', ...
    'tests/validate_autosar_entrypointsTest.m'});
assertSuccess(results);
```

The published `APPROVED-FULL-20261104-01` package verifies **pre-remediation source**, not these subsequent warning-policy/runtime changes. A fresh approval-bound Stages 0–13 regression is required before publishing a delivery that includes this remediation. No such new full regression, source promotion or warning acceptance was performed during the focused work.

The shell regression commands above use fake MATLAB/local fixtures; optional dashboard tests use mocked fixtures/requests. They validate orchestration contracts, not current model semantics or license/toolchain readiness. Documentation-only onboarding does not require running MATLAB, launching a pipeline or starting the dashboard.
