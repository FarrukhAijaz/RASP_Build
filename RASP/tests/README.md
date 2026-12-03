# Tests

`test_cases.xlsx` is the developer-provided test input. It is validated in Stage 8 (Excel Test Input Validation).
See `test_manager/` and `test_data/` below.

## Validation tiers and prerequisites

Use the [installation/operator guide](../agents/README.md) first. A fresh local clone of revision `4386024bc0b5c126c1d19249bc7bafecc039500f` passed source-distribution checks: required runtime/tests/agents and binary inputs were present, all 163 LFS files were materialized and hash-verified, 36 Node tests and both fake-supervisor suites passed. This local-object check did not execute MATLAB or verify remote downloads. Keep source completeness separate from engineering acceptance, and verify the requested test files exist before running them.

- **Orchestration fixtures:** Bash fake-supervisor and Node tests validate runtime/dashboard contracts, not real MATLAB stage behavior, licensing, model semantics or live specialist delegation. The canonical guide lists focused commands; no npm dependency installation is required for the dashboard suite.
- **Focused MATLAB unit tests:** use the existing `matlab.unittest` files and focused commands in the canonical guide. Generic MCP `run_matlab_test_file` or an approved `evaluate_matlab_code` call can run owned test files; confirm the exact session, inputs, outputs and scope. Do not infer full MIL/SIL acceptance from helper tests.
- **Engineering regression:** Stage 8 validates the developer workbook; Stage 9 creates cases/harnesses; Stages 10/12 execute full MIL/SIL through approved isolated supervision. RASP requires its documented licensed products, including Simulink Test; SATK's optional-toolbox guidance does not reduce these prerequisites.
- **Native graphical benchmark:** the [generic-MCP verification helper](../agents/README.md#native-graphical-benchmark-via-generic-matlab-mcp) builds the candidate and runs native Simulink Test baseline trajectories, separate from helper unit tests. Live results are 535/535 workbook rows, 9/9 frozen-candidate cases and 14/14 fixtures without calling SATK tools. The coordinator repeated bounded acceptance in a fresh generic-MCP process with SATK absent from the MATLAB path and confirmed owned-process cleanup; this is not an uninstall claim. Latest evidence is coordinator-local, not clone-distributed; see the canonical guide. This does not resolve the historical external-reference overlap-policy difference or validate core Stages 1–12 through MCP.
- **Optional SATK benchmark tests:** Gherkin `model_test` uses SATK tools and its prerequisites. Generic MATLAB MCP does not provide that tool. Existing benchmark evidence is separate from DTC pipeline acceptance, including the retained 8/9 native-interface boundary result and overlap-policy difference.

No documentation update or connection test authorizes broad MATLAB runs. See the [RASP workflow skill](../.github/skills/rasp-workflow/SKILL.md) and preserve test expectations, tolerances, historical results and frozen benchmark files.

## Workbook format

Simulink Test Excel scenario layout, one sheet per scenario named `Scenario_<n>`:

| Rows | Content |
|---|---|
| 1 | Group header: `Test Line`, `Trace`, `Repeat`, `Notes`, `Inputs` (merged), `Expected Outputs` |
| 2 | Column names: the four fixed columns, then the model signal names |
| 3-8 | `Type`, `Source` (`Input` / `Expected Output`), `PortIndex`, `Interpolation` (`zoh`), `Unit`, `Reserved` |
| 9+ | One test line per row |

- `Trace` holds the test ID `TC-<REQ-ID>-<NN>`, which also names the requirement verified.
- `Repeat` is the number of base-rate cycles (0.01 s) the line is held.
- `Notes` is `<Type>: <description>` with Type one of Functional, Boundary, Robustness, Regression, Other.
- Lines run in order as one continuous timeline; expected outputs are checked on the last cycle of each line.

Development-only native entrypoint (run only in a reviewed, owned development copy): this bypasses supervisor isolation/checkpoints. For an agent-driven approved run, follow the canonical supervisor workflow rather than invoking this in approved source.

```
matlab -batch "run('pipeline/stage8_test_input_validation/run_test_input_validation.m')"
```
