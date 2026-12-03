# Stage 10 Model-in-the-Loop Test Report

- Run: RUN-2026-0001
- Generated: 2026-10-20T16:29:25
- Status: **WARNING**
- Model: `model/autosar/iacc_dtc_manager_v0.1.0_60f91f56/iacc_dtc_manager.slx` (SHA-256 `e7ab2f31c722a6ffbae4050df9ec5f1084210c839e049b3628d5ce2545881acd`, unchanged by this run)
- Test file: `tests/test_manager/iacc_dtc_manager_tests.mldatx`
- Native results: `tests/test_results/mil_results.mldatx`
- MIL configuration: simulation mode Normal (model setting `normal`), Fixed-step solver `FixedStepDiscrete`, step 0.01 s, MATLAB 2024b, harness `DtcHarness`
- Scope: **ALL**
- Test Manager: Passed in 53 s
- Tests: 27 total, 27 selected, 27 passed, 0 failed, 0 not selected
- Requirements verified: 2 of 2
- Checks: 9; errors: 0; warnings: 5

## Requirement Verification Status

| Requirement | Tests | Passed | Failed | Not run | Status |
|---|---|---|---|---|---|
| REQ-DTC-002 | 16 | 16 | 0 | 0 | **Verified** |
| REQ-DTC-003 | 11 | 11 | 0 | 0 | **Verified** |

## Checks

| Check | Description | Result | Errors | Warnings |
|---|---|---|---|---|
| `M10-01` | Model configured for MIL (Normal mode, fixed-step) | PASS | 0 | 0 |
| `M10-02` | Every test is executed or explicitly not selected | PASS | 0 | 0 |
| `M10-03` | All executed MIL tests pass | PASS | 0 | 0 |
| `M10-04` | Actual outputs equal expected outputs (reference simulation) | PASS | 0 | 0 |
| `M10-05` | Test Manager outcomes agree with the reference comparison | PASS | 0 | 0 |
| `M10-06` | Passed tests produce no simulation errors or messages | PASS | 0 | 0 |
| `M10-07` | Every executed result is linked to its requirement | PASS | 0 | 0 |
| `M10-08` | Every requirement is verified by passing tests | PASS | 0 | 0 |
| `M10-09` | Model, test file and input data unchanged | PASS | 0 | 0 |

## Test Results

| Test ID | Requirement | Line | Type | Outcome | Expected | Actual | Time (s) |
|---|---|---|---|---|---|---|---|
| TC-REQ-DTC-002-01 | REQ-DTC-002 | 1 | functional | Passed | `IACCM_bDtcDrvrSelnInvld=0` | `IACCM_bDtcDrvrSelnInvld=0` | 33.7 |
| TC-REQ-DTC-002-02 | REQ-DTC-002 | 2 | robustness | Passed | `IACCM_bDtcDrvrSelnInvld=0` | `IACCM_bDtcDrvrSelnInvld=0` | 0.7 |
| TC-REQ-DTC-002-03 | REQ-DTC-002 | 3 | robustness | Passed | `IACCM_bDtcDrvrSelnInvld=0` | `IACCM_bDtcDrvrSelnInvld=0` | 0.6 |
| TC-REQ-DTC-002-04 | REQ-DTC-002 | 4 | boundary | Passed | `IACCM_bDtcDrvrSelnInvld=0` | `IACCM_bDtcDrvrSelnInvld=0` | 0.4 |
| TC-REQ-DTC-002-05 | REQ-DTC-002 | 5 | functional | Passed | `IACCM_bDtcDrvrSelnInvld=0` | `IACCM_bDtcDrvrSelnInvld=0` | 0.7 |
| TC-REQ-DTC-002-06 | REQ-DTC-002 | 6 | boundary | Passed | `IACCM_bDtcDrvrSelnInvld=0` | `IACCM_bDtcDrvrSelnInvld=0` | 0.3 |
| TC-REQ-DTC-002-07 | REQ-DTC-002 | 7 | functional | Passed | `IACCM_bDtcDrvrSelnInvld=0` | `IACCM_bDtcDrvrSelnInvld=0` | 0.3 |
| TC-REQ-DTC-002-08 | REQ-DTC-002 | 8 | boundary | Passed | `IACCM_bDtcDrvrSelnInvld=1` | `IACCM_bDtcDrvrSelnInvld=1` | 0.3 |
| TC-REQ-DTC-003-01 | REQ-DTC-003 | 9 | functional | Passed | `IACCM_bDtcDrvrSelnInvld=1` | `IACCM_bDtcDrvrSelnInvld=1` | 0.3 |
| TC-REQ-DTC-003-02 | REQ-DTC-003 | 10 | functional | Passed | `IACCM_bDtcDrvrSelnInvld=1` | `IACCM_bDtcDrvrSelnInvld=1` | 0.3 |
| TC-REQ-DTC-003-03 | REQ-DTC-003 | 11 | functional | Passed | `IACCM_bDtcDrvrSelnInvld=0` | `IACCM_bDtcDrvrSelnInvld=0` | 0.3 |
| TC-REQ-DTC-002-09 | REQ-DTC-002 | 12 | functional | Passed | `IACCM_bDtcDrvrSelnInvld=1` | `IACCM_bDtcDrvrSelnInvld=1` | 0.3 |
| TC-REQ-DTC-003-04 | REQ-DTC-003 | 13 | functional | Passed | `IACCM_bDtcDrvrSelnInvld=0` | `IACCM_bDtcDrvrSelnInvld=0` | 0.3 |
| TC-REQ-DTC-002-10 | REQ-DTC-002 | 14 | functional | Passed | `IACCM_bDtcDrvrSelnInvld=1` | `IACCM_bDtcDrvrSelnInvld=1` | 0.3 |
| TC-REQ-DTC-003-05 | REQ-DTC-003 | 15 | functional | Passed | `IACCM_bDtcDrvrSelnInvld=0` | `IACCM_bDtcDrvrSelnInvld=0` | 0.3 |
| TC-REQ-DTC-002-11 | REQ-DTC-002 | 16 | functional | Passed | `IACCM_bDtcDrvrSelnInvld=1` | `IACCM_bDtcDrvrSelnInvld=1` | 0.3 |
| TC-REQ-DTC-003-06 | REQ-DTC-003 | 17 | functional | Passed | `IACCM_bDtcDrvrSelnInvld=0` | `IACCM_bDtcDrvrSelnInvld=0` | 0.3 |
| TC-REQ-DTC-002-12 | REQ-DTC-002 | 18 | functional | Passed | `IACCM_bDtcDrvrSelnInvld=1` | `IACCM_bDtcDrvrSelnInvld=1` | 0.3 |
| TC-REQ-DTC-003-07 | REQ-DTC-003 | 19 | functional | Passed | `IACCM_bDtcDrvrSelnInvld=0` | `IACCM_bDtcDrvrSelnInvld=0` | 0.3 |
| TC-REQ-DTC-002-13 | REQ-DTC-002 | 20 | functional | Passed | `IACCM_bDtcDrvrSelnInvld=1` | `IACCM_bDtcDrvrSelnInvld=1` | 0.3 |
| TC-REQ-DTC-003-08 | REQ-DTC-003 | 21 | functional | Passed | `IACCM_bDtcDrvrSelnInvld=1` | `IACCM_bDtcDrvrSelnInvld=1` | 0.3 |
| TC-REQ-DTC-003-09 | REQ-DTC-003 | 22 | robustness | Passed | `IACCM_bDtcDrvrSelnInvld=0` | `IACCM_bDtcDrvrSelnInvld=0` | 0.3 |
| TC-REQ-DTC-002-14 | REQ-DTC-002 | 23 | boundary | Passed | `IACCM_bDtcDrvrSelnInvld=0` | `IACCM_bDtcDrvrSelnInvld=0` | 0.3 |
| TC-REQ-DTC-002-15 | REQ-DTC-002 | 24 | boundary | Passed | `IACCM_bDtcDrvrSelnInvld=1` | `IACCM_bDtcDrvrSelnInvld=1` | 0.3 |
| TC-REQ-DTC-003-10 | REQ-DTC-003 | 25 | functional | Passed | `IACCM_bDtcDrvrSelnInvld=0` | `IACCM_bDtcDrvrSelnInvld=0` | 0.3 |
| TC-REQ-DTC-002-16 | REQ-DTC-002 | 26 | boundary | Passed | `IACCM_bDtcDrvrSelnInvld=1` | `IACCM_bDtcDrvrSelnInvld=1` | 0.3 |
| TC-REQ-DTC-003-11 | REQ-DTC-003 | 27 | functional | Passed | `IACCM_bDtcDrvrSelnInvld=0` | `IACCM_bDtcDrvrSelnInvld=0` | 0.3 |

## Failed-Test Diagnostics

None.

## Findings

None.

## Assumptions

- Normal simulation mode (model-in-the-loop) is forced for every test case in memory; the saved test file keeps its Stage 9 settings and is verified byte-identical after the run.
- Pass or fail comes from Test Manager (custom criteria, exact match, tolerance 0). An independent single-pass simulation of the whole scenario supplies the recorded actual values and must agree with every Test Manager outcome.
- Requirement verification status is derived from the results of the linked tests (Verified: all tests of the requirement passed; Failed: any failed; Not run: a test did not execute); it is not written back to the requirement set.
- Release builds must run with RASP_MIL_SCOPE=ALL (default). AFFECTED runs report the unselected tests explicitly as NOT_SELECTED.
- No failed test has an approved waiver; any failure stops the pipeline (no approvals file exists).
