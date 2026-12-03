# Stage 11 — AUTOSAR C Code Generation Report

- Run: `RUN-2026-0001` (2026-10-20T17:21:40)
- Status: **WARNING**
- Model: `model/autosar/iacc_dtc_manager_v0.1.0_60f91f56/iacc_dtc_manager.slx`
- Model SHA-256: `e7ab2f31c722a6ffbae4050df9ec5f1084210c839e049b3628d5ce2545881acd`
- Code package: [generated_code/iacc_dtc_manager_v0.1.0_60f91f56](../generated_code/iacc_dtc_manager_v0.1.0_60f91f56)
- Configuration: autosar.tlc, AUTOSAR R22-11, C, Fixed-step solver `FixedStepDiscrete` step 0.01 s, target `Intel->x86-64 (Windows64)`
- Generation time: 83 s
- Files: 480 (C: 1, headers: 3, ARXML: 4); generated source lines: 341
- gcc warnings: 0; static-analysis findings: 0; requirements traced into code: 2 of 2
- Checks: 10; errors: 0; warnings: 7

## Checks

| Check | Description | Result | Errors | Warnings |
|---|---|---|---|---|
| `C11-01` | Model configuration is valid for AUTOSAR code generation | PASSED | 0 | 0 |
| `C11-02` | AUTOSAR C code and ARXML generated without errors | PASSED | 0 | 0 |
| `C11-03` | Runnables, ports and calibration parameters are present in the generated code | PASSED | 0 | 0 |
| `C11-04` | Generated ARXML is well-formed and matches the AUTOSAR specification | PASSED | 0 | 0 |
| `C11-05` | Generated ARXML has the same structure as the Stage 6 ARXML | PASSED | 0 | 0 |
| `C11-06` | Generated C code compiles with strict gcc warnings (C99) | PASSED | 0 | 0 |
| `C11-07` | Static analysis of the generated code has no unapproved findings | WARNING | 0 | 1 |
| `C11-08` | Every verified requirement is referenced in the generated code | PASSED | 0 | 0 |
| `C11-09` | Generated code contains no floating-point types | PASSED | 0 | 0 |
| `C11-10` | Approved model file is unchanged by code generation | PASSED | 0 | 0 |

## Findings

- **WARNING** `C11-07` Polyspace: Polyspace Bug Finder is not licensed; gcc strict warnings and clang-tidy (clang-analyzer, bugprone, cert) were used instead.

## Settings Overridden In Memory

| Parameter | Saved value | Used for generation |
|---|---|---|
| `GenCodeOnly` | on | on |
| `GenerateReport` | off | on |
| `LaunchReport` | off | off |
| `ReqsInCode` | off | on |

## Assumptions

- Code is generated with Embedded Coder and AUTOSAR Blockset on a temporary copy of the model folder; the approved model file is verified byte-identical afterwards. GenCodeOnly, GenerateReport and ReqsInCode are switched on in memory only so that the report and requirement comments are produced.
- The hardware target is the model's saved device type (Intel->x86-64 (Windows64)); it is a placeholder and must be set to the real ECU before the code is deployed.
- Compilation uses the stub BSW headers (Platform_Types.h, Std_Types.h, Compiler.h) and the RTE stub that ship with AUTOSAR Blockset; the real RTE and BSW of the target ECU replace them at integration.
- C99 is assumed as the language standard for the compile check; no project coding standard (for example MISRA C) is configured yet.
- Generated files carry a generation timestamp and model checksum, so their hashes differ between runs; the manifest records the hashes of this run.
- No approvals file lists accepted static-analysis findings; any finding stops the pipeline.
