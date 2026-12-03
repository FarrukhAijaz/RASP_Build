# Stage 9 Simulink Test Suite and Harness Report

- Run: RUN-2026-0001
- Generated: 2026-10-20T15:39:06
- Status: **WARNING**
- Model: `model/autosar/iacc_dtc_manager_v0.1.0_60f91f56/iacc_dtc_manager.slx` (SHA-256 `e7ab2f31c722a6ffbae4050df9ec5f1084210c839e049b3628d5ce2545881acd`, unchanged by this run)
- Test file: `tests/test_manager/iacc_dtc_manager_tests.mldatx`
- Harness: `DtcHarness` (owner `iacc_dtc_manager`, file `model/harnesses/DtcHarness.slx`)
- Suites: 2, test cases: 27, requirement links: 27, requirements covered: 2
- Checks: 8; errors: 0; warnings: 0

## Checks

| Check | Description | Result | Errors | Warnings |
|---|---|---|---|---|
| `T9-01` | Test file exists and reloads | PASS | 0 | 0 |
| `T9-02` | One test suite per requirement | PASS | 0 | 0 |
| `T9-03` | Every dataset test ID has exactly one test case | PASS | 0 | 0 |
| `T9-04` | Test cases use the model harness, a stop time and mapped inputs | PASS | 0 | 0 |
| `T9-05` | Custom assessment is enabled for every test case | PASS | 0 | 0 |
| `T9-06` | Every test case links to its requirement | PASS | 0 | 0 |
| `T9-07` | Model harness opens and compiles | PASS | 0 | 0 |
| `T9-08` | Test case expected values match the dataset | PASS | 0 | 0 |

## Findings

None.

## Test Suites

| Suite | Test cases |
|---|---|
| REQ-DTC-002 | 16 |
| REQ-DTC-003 | 11 |

## Test Traceability

| Test ID | Requirement | Suite | Stop time (s) | Linked requirement | Assessment |
|---|---|---|---|---|---|
| TC-REQ-DTC-002-01 | REQ-DTC-002 | REQ-DTC-002 | 0.00 | REQ-DTC-002 | custom criteria |
| TC-REQ-DTC-002-02 | REQ-DTC-002 | REQ-DTC-002 | 0.10 | REQ-DTC-002 | custom criteria |
| TC-REQ-DTC-002-03 | REQ-DTC-002 | REQ-DTC-002 | 0.16 | REQ-DTC-002 | custom criteria |
| TC-REQ-DTC-002-04 | REQ-DTC-002 | REQ-DTC-002 | 0.20 | REQ-DTC-002 | custom criteria |
| TC-REQ-DTC-002-05 | REQ-DTC-002 | REQ-DTC-002 | 0.21 | REQ-DTC-002 | custom criteria |
| TC-REQ-DTC-002-06 | REQ-DTC-002 | REQ-DTC-002 | 0.25 | REQ-DTC-002 | custom criteria |
| TC-REQ-DTC-002-07 | REQ-DTC-002 | REQ-DTC-002 | 0.26 | REQ-DTC-002 | custom criteria |
| TC-REQ-DTC-002-08 | REQ-DTC-002 | REQ-DTC-002 | 0.31 | REQ-DTC-002 | custom criteria |
| TC-REQ-DTC-002-09 | REQ-DTC-002 | REQ-DTC-002 | 0.41 | REQ-DTC-002 | custom criteria |
| TC-REQ-DTC-002-10 | REQ-DTC-002 | REQ-DTC-002 | 0.47 | REQ-DTC-002 | custom criteria |
| TC-REQ-DTC-002-11 | REQ-DTC-002 | REQ-DTC-002 | 0.53 | REQ-DTC-002 | custom criteria |
| TC-REQ-DTC-002-12 | REQ-DTC-002 | REQ-DTC-002 | 0.59 | REQ-DTC-002 | custom criteria |
| TC-REQ-DTC-002-13 | REQ-DTC-002 | REQ-DTC-002 | 0.65 | REQ-DTC-002 | custom criteria |
| TC-REQ-DTC-002-14 | REQ-DTC-002 | REQ-DTC-002 | 0.69 | REQ-DTC-002 | custom criteria |
| TC-REQ-DTC-002-15 | REQ-DTC-002 | REQ-DTC-002 | 0.72 | REQ-DTC-002 | custom criteria |
| TC-REQ-DTC-002-16 | REQ-DTC-002 | REQ-DTC-002 | 0.79 | REQ-DTC-002 | custom criteria |
| TC-REQ-DTC-003-01 | REQ-DTC-003 | REQ-DTC-003 | 0.34 | REQ-DTC-003 | custom criteria |
| TC-REQ-DTC-003-02 | REQ-DTC-003 | REQ-DTC-003 | 0.35 | REQ-DTC-003 | custom criteria |
| TC-REQ-DTC-003-03 | REQ-DTC-003 | REQ-DTC-003 | 0.36 | REQ-DTC-003 | custom criteria |
| TC-REQ-DTC-003-04 | REQ-DTC-003 | REQ-DTC-003 | 0.42 | REQ-DTC-003 | custom criteria |
| TC-REQ-DTC-003-05 | REQ-DTC-003 | REQ-DTC-003 | 0.48 | REQ-DTC-003 | custom criteria |
| TC-REQ-DTC-003-06 | REQ-DTC-003 | REQ-DTC-003 | 0.54 | REQ-DTC-003 | custom criteria |
| TC-REQ-DTC-003-07 | REQ-DTC-003 | REQ-DTC-003 | 0.60 | REQ-DTC-003 | custom criteria |
| TC-REQ-DTC-003-08 | REQ-DTC-003 | REQ-DTC-003 | 0.66 | REQ-DTC-003 | custom criteria |
| TC-REQ-DTC-003-09 | REQ-DTC-003 | REQ-DTC-003 | 0.67 | REQ-DTC-003 | custom criteria |
| TC-REQ-DTC-003-10 | REQ-DTC-003 | REQ-DTC-003 | 0.73 | REQ-DTC-003 | custom criteria |
| TC-REQ-DTC-003-11 | REQ-DTC-003 | REQ-DTC-003 | 0.80 | REQ-DTC-003 | custom criteria |

## Input Data

- `tests/test_data/Scenario_1_inputs.mat`: scenario Scenario_1, 81 cycles

## Assumptions

- Each dataset test ID becomes one simulation test case on the shared harness. A case replays the scenario timeline from the model's initial state up to the end of its own line (StopTime), so state persists as in the workbook and every case is independent.
- Inputs are taken from MAT files generated from the Stage 8 normalized dataset (tests/test_data/<scenario>_inputs.mat, one uint8 sample per base-rate cycle, mapped by port order) because Test Manager cannot read the Script.md-style Scenario sheet signal names directly.
- Expected outputs are asserted by a custom criteria callback on the last sample of the line (tolerance 0, exact), and the last sample time is checked to catch an early stop. Baseline criteria are not used because they are valid only for baseline tests.
- No test iterations are created; the workbook defines no parameter sweeps.
- Creating the external harness adds iacc_dtc_manager_harnessInfo.xml next to the model; the model, its .slmx and .sldd stay byte-identical.
- Requirement links are stored in tests/test_manager/iacc_dtc_manager_tests~mldatx.slmx. Tests are created here and executed in Stage 10.
