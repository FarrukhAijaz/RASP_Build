# Stage 7 Model Advisor Report

- Run: RUN-2026-0001
- Generated: 2026-10-20T14:43:45
- Status: **WARNING**
- Model: `model/autosar/iacc_dtc_manager_v0.1.0_60f91f56/iacc_dtc_manager.slx` (SHA-256 `e7ab2f31c722a6ffbae4050df9ec5f1084210c839e049b3628d5ce2545881acd`, unchanged by this run)
- Catalog version: 0.1.0, 22 checks in 10 groups
- Model Advisor HTML report: `reports/stage7_model_advisor/stage7_model_advisor_report.html`
- Automatic fixes applied: 0 (none approved)

## Summary by Group

| Group | Policy | Passed | Warning | Failed |
|---|---|---|---|---|
| requirementsTraceability | mandatory | 2 | 0 | 0 |
| modelArchitecture | mandatory | 2 | 0 | 0 |
| autosarCompliance | mandatory | 3 | 0 | 0 |
| namingConventions | warning | 3 | 0 | 0 |
| dataTypes | mandatory | 2 | 0 | 0 |
| sampleTimesAndTiming | mandatory | 2 | 0 | 0 |
| stateflowRules | warning | 2 | 0 | 0 |
| codeGenerationCompatibility | mandatory | 2 | 0 | 0 |
| testReadiness | mandatory | 2 | 0 | 0 |
| safetyAndProjectRules | mandatory | 2 | 0 | 0 |

## Checks

| Check | Group | Policy | Result | Model Advisor | Detail |
|---|---|---|---|---|---|
| `rasp.trace.links_complete` | requirementsTraceability | mandatory | PASS | Passed | PASS: 37 requirement links validate against the Stage 4 manifest and the current requirements. |
| `rasp.trace.requirement_coverage` | requirementsTraceability | mandatory | PASS | Passed | PASS: All 2 active requirements are implemented and the manifest matches the requirements source hash. |
| `rasp.arch.structure_matches_manifest` | modelArchitecture | mandatory | PASS | Passed | PASS: All manifest elements resolve by SID and the model holds 58 blocks, all known to the manifest. |
| `rasp.arch.connectivity` | modelArchitecture | mandatory | PASS | Passed | PASS: All ports of 58 blocks are connected. |
| `rasp.autosar.target_and_schema` | autosarCompliance | mandatory | PASS | Passed | PASS: Target autosar.tlc, schema R22-11 and a matching ARXML schema location. |
| `rasp.autosar.ports_runnables_match_spec` | autosarCompliance | mandatory | PASS | Passed | PASS: 5 inports, 1 outports, both runnables and the 0.01 s timing event match the AUTOSAR specification. |
| `rasp.autosar.arxml_current` | autosarCompliance | mandatory | PASS | Passed | PASS: 4 ARXML files and the model file match the Stage 6 manifest hashes. |
| `rasp.naming.signal_prefixes` | namingConventions | warning | PASS | Passed | PASS: All 8 interface and calibration names keep the upstream prefixes IP_, IACCM_. |
| `rasp.naming.identifiers` | namingConventions | warning | PASS | Passed | PASS: 13 port, subsystem, chart and state names are valid identifiers. |
| `rasp.naming.project_names` | namingConventions | warning | PASS | Passed | PASS: 7 project, model and ARXML file names follow the snake_case convention. |
| `rasp.types.interface_and_parameter_types` | dataTypes | mandatory | PASS | Passed | PASS: 6 ports and 2 calibration parameters have the specified data types. |
| `rasp.types.no_floating_point` | dataTypes | mandatory | PASS | Passed | PASS: No signal of 58 blocks uses double or single. |
| `rasp.timing.fixed_step_discrete` | sampleTimesAndTiming | mandatory | PASS | Passed | PASS: Fixed-step discrete solver with a 0.01 s base step and continuous time off. |
| `rasp.timing.sample_times_consistent` | sampleTimesAndTiming | mandatory | PASS | Passed | PASS: Every block runs at the 0.01 s base rate or is constant. |
| `rasp.stateflow.chart_completeness` | stateflowRules | warning | PASS | Passed | PASS: 1 chart(s): each has a default transition, labelled transitions, and reachable states with exits. |
| `rasp.stateflow.requirement_ids` | stateflowRules | warning | PASS | Passed | PASS: All 4 chart states and transitions carry active requirement IDs. |
| `rasp.codegen.model_configuration` | codeGenerationCompatibility | mandatory | PASS | Passed | PASS: Model configuration is complete for AUTOSAR code generation and autosar.api.validateModel reports no errors. |
| `rasp.codegen.build_reproduces_arxml` | codeGenerationCompatibility | mandatory | PASS | Passed | PASS: A fresh build reproduces all 4 Stage 6 ARXML files (ignoring the generation time and element UUIDs). |
| `rasp.test.interface_testable` | testReadiness | mandatory | PASS | Passed | PASS: All root ports are scalar integer or boolean signals and all calibration parameters are available for tests. |
| `rasp.test.planned_tests` | testReadiness | mandatory | PASS | Passed | INFO: The test workbook tests/test_cases.xlsx exists; Stage 8 validates its content. |
| `rasp.safety.prohibited_constructs` | safetyAndProjectRules | mandatory | PASS | Passed | PASS: None of 58 blocks is prohibited or unsafe, all delays have initial conditions and integer arithmetic saturates. |
| `rasp.safety.provenance` | safetyAndProjectRules | mandatory | PASS | Passed | PASS: Requirements, Stage 4 model, Stage 5 links and Stage 6 AUTOSAR copy form an unbroken, hash-verified chain. |

## Failed Mandatory Checks

None.

## Warnings

None.

## Auto-Correction Log

No automatic fix was applied. Recommendations above are not applied; see `artifacts/stage7/auto_correction_log.json`.

## Assumptions

- Floating-point data types (double, single) are prohibited for this component because the interface and calibration values are integer or boolean.
- A missing tests/test_cases.xlsx is a warning here; the workbook is supplied and validated before Stage 8.
- No automatic fix is approved (checks/model_advisor/approved_fixes.json is empty), so findings are reported with recommendations only.
- Signal and calibration names must start with the upstream prefixes IP_ or IACCM_ (pipeline_config.json signalPrefixPolicy).
