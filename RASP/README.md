# RASP — Requirements-to-AUTOSAR Simulink Pipeline

RASP provides its own supervisor and ten specialist agent roles for a reviewed, local engineering workflow: requirements and structured model/AUTOSAR specifications → isolated Stages 0–13 → AUTOSAR Classic component C/headers/ARXML → MIL/SIL evidence → checksummed local delivery. The current implementation is the iACC DTC Manager pilot, not arbitrary component synthesis from prose.

## Start here

1. Read the [operator and installation guide](agents/README.md), [pipeline specification](Script.md), and [RASP workflow skill](.github/skills/rasp-workflow/SKILL.md).
2. Check [delivery completeness](agents/README.md#acquiring-a-local-checkout) before treating a clone as runnable.
3. Prepare the [engineering prerequisites](agents/README.md#prerequisites). The documented pilot uses Linux/GNU and MATLAB/Simulink **R2024b**, licensed engineering products, Git LFS, Node.js 18+, and host compiler/analyzer tools.
4. For VS Code, configure [generic MATLAB MCP](agents/README.md#generic-matlab-mcp-setup-without-satk), then verify [agent discovery and model selection](agents/README.md#vs-code-discovery-and-agent-selection). No Simulink Agentic Toolkit (SATK) installation or initializer is required for this baseline setup.
5. Begin with a plan-only request. Obtain separate approval before executing stages, changing functional inputs, accepting warnings, or promoting a delivery.

## Delivery status: local source distribution verified

A fresh local clone of revision `4386024bc0b5c126c1d19249bc7bafecc039500f` passed bounded source-distribution verification: 1,316 files, eleven agents and the workflow skill, fourteen stage entrypoints, 24 graphical MATLAB helpers and all required inputs/specifications were present. All 163 LFS files were materialized from 118 verified local objects, with zero remaining pointers. The frozen manifest's 43 files validated; 36 Node tests, both fake-supervisor suites and shell syntax checks passed. The clone remained clean.

This proves local source completeness, not remote LFS availability, a published release or full engineering acceptance. The check used local Git/LFS objects without network downloads or MATLAB execution. A clone receives committed content, not uncommitted additions; verify the selected revision and its actual assets before execution.

A reviewed standalone source distribution must include the project, native runners/configuration, RASP agent/skill definitions, runtime/contracts/schemas/tests, and real binary/LFS inputs. A generated Stage 13 delivery archive and workstation-specific sibling run history are not automatically a complete installable source distribution. No release commit or remote publication is implied by this guide.

## Execution modes and optional integrations

| Mode | What actually runs |
|---|---|
| Deterministic CLI / optional [local dashboard](orchestration/README.md) | Bash supervises native MATLAB batch stages, gates, isolated snapshots and evidence. It does not invoke LLM specialists. |
| RASP agents in VS Code | Select `rasp-supervisor` or an owning specialist. Generic server `matlab` supplies MATLAB tools and externally serviced [dedicated-session stage dispatch](agents/README.md#dedicated-mcp-stage-dispatch). Supervisor-validated receipts/gates, not chat text, establish completion; the coordinator verified live dedicated MCP Stage 0. Stages 1–12 through MCP and live VS Code multiagent execution remain unverified. Batch stays default; the dashboard has no MCP transport integration. |
| Native graphical benchmark | Generic MATLAB MCP runs the [native candidate/Simulink Test helper](agents/README.md#native-graphical-benchmark-via-generic-matlab-mcp): live 535/535 workbook rows, 9/9 frozen-candidate trajectories and 14/14 fixtures. The coordinator subsequently verified the same bounded acceptance in a fresh MATLAB process with SATK absent from the path; generic MCP and licensed products remain required. |
| Optional SATK workflows | Additional Simulink inspection/editing/testing tools and skills, used by separate historical benchmarks/reference preparation. SATK-specific `model_test` evidence is not a generic-MCP capability. |

“Local” describes the checkout, MATLAB execution and evidence location, not offline AI inference. Hosted models may need network access and process submitted context under organization policy. Installation downloads, MATLAB licensing and MCP telemetry have separate requirements; see the canonical guide. Neither SATK, n8n, Codebeamer nor a cloud deployment is mandatory for baseline RASP.

## Verification and boundaries

Use the [test guide](tests/README.md) to distinguish fixture tests, focused MATLAB tests and full engineering regression. [CI/CD](ci/README.md) is not an implemented deployment service. Existing historical runs are evidence for their own source snapshots, not verification of every current dirty/untracked change or all live specialists.

The separate DcsnMkngIACCM native-interface boundary replay matched **8/9 trajectories and 50/54 mode samples**; the deliberate overlap-policy difference remains unresolved, not silently repaired. See the [bounded benchmark evidence](agents/README.md#optional-satk-and-historical-benchmarks).

Outputs are host-validated component artifacts, not ECU deployment: production RTE/BSW, OS scheduling, flashing, HIL, safety certification and target qualification are outside scope. Warning acknowledgement, functional approval and source promotion are distinct human-owned decisions. The dashboard is loopback-only and must not be exposed as a shared production service.
