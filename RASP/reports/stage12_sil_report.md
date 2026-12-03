# Stage 12 Software-in-the-Loop Test Report

- Run: RUN-2026-0001
- Generated: 2026-10-20T19:58:32
- Status: **WARNING**
- Model: `model/autosar/iacc_dtc_manager_v0.1.0_60f91f56/iacc_dtc_manager.slx` (SHA-256 `e7ab2f31c722a6ffbae4050df9ec5f1084210c839e049b3628d5ce2545881acd`, unchanged by this run)
- Test file: `tests/test_manager/iacc_dtc_manager_tests.mldatx`
- Native results: `tests/test_results/sil_results.mldatx`
- Build log: `artifacts/stage12/sil_build.log`
- SIL configuration: Software-in-the-Loop (SIL) on every test case, Fixed-step solver `FixedStepDiscrete`, step 0.01 s, hardware `Intel->x86-64 (Linux 64)` (saved in model: `Intel->x86-64 (Windows64)`), MATLAB 2024b, harness `DtcHarness`
- Scope: **ALL**
- Test Manager: Passed in 184 s
- Tests: 27 total, 27 selected, 27 passed, 0 failed, 0 not selected
- Requirements verified: 2 of 2
- MIL/SIL: 8 signals compared over 81 cycles, 0 not equivalent
- Checks: 11; errors: 0; warnings: 6

## Requirement Verification Status

| Requirement | Tests | Passed | Failed | Not run | Status |
|---|---|---|---|---|---|
| REQ-DTC-002 | 16 | 16 | 0 | 0 | **Verified** |
| REQ-DTC-003 | 11 | 11 | 0 | 0 | **Verified** |

## Checks

| Check | Description | Result | Errors | Warnings |
|---|---|---|---|---|
| `S12-01` | SIL configured and compiled code built (fixed-step solver, SIL mode on every case) | WARNING | 0 | 1 |
| `S12-02` | Every test is executed or explicitly not selected | PASS | 0 | 0 |
| `S12-03` | All executed SIL tests pass | PASS | 0 | 0 |
| `S12-04` | SIL outputs equal expected outputs (reference simulation) | PASS | 0 | 0 |
| `S12-05` | Test Manager outcomes agree with the reference comparison | PASS | 0 | 0 |
| `S12-06` | Passed tests produce no simulation errors or messages | PASS | 0 | 0 |
| `S12-07` | Every executed result is linked to its requirement | PASS | 0 | 0 |
| `S12-08` | Every requirement is verified by passing SIL tests | PASS | 0 | 0 |
| `S12-09` | MIL and SIL outputs are equivalent within the approved tolerances in every cycle | PASS | 0 | 0 |
| `S12-10` | Code run in SIL equals the Stage 11 code package (comments ignored) | PASS | 0 | 0 |
| `S12-11` | Model, test file, harness, input data and MIL reference unchanged | PASS | 0 | 0 |

## Test Results

| Test ID | Requirement | Line | Type | Outcome | Expected | Actual | Time (s) |
|---|---|---|---|---|---|---|---|
| TC-REQ-DTC-002-01 | REQ-DTC-002 | 1 | functional | Passed | `IACCM_bDtcDrvrSelnInvld=0` | `IACCM_bDtcDrvrSelnInvld=0` | 60.7 |
| TC-REQ-DTC-002-02 | REQ-DTC-002 | 2 | robustness | Passed | `IACCM_bDtcDrvrSelnInvld=0` | `IACCM_bDtcDrvrSelnInvld=0` | 6.0 |
| TC-REQ-DTC-002-03 | REQ-DTC-002 | 3 | robustness | Passed | `IACCM_bDtcDrvrSelnInvld=0` | `IACCM_bDtcDrvrSelnInvld=0` | 5.1 |
| TC-REQ-DTC-002-04 | REQ-DTC-002 | 4 | boundary | Passed | `IACCM_bDtcDrvrSelnInvld=0` | `IACCM_bDtcDrvrSelnInvld=0` | 4.3 |
| TC-REQ-DTC-002-05 | REQ-DTC-002 | 5 | functional | Passed | `IACCM_bDtcDrvrSelnInvld=0` | `IACCM_bDtcDrvrSelnInvld=0` | 6.3 |
| TC-REQ-DTC-002-06 | REQ-DTC-002 | 6 | boundary | Passed | `IACCM_bDtcDrvrSelnInvld=0` | `IACCM_bDtcDrvrSelnInvld=0` | 4.6 |
| TC-REQ-DTC-002-07 | REQ-DTC-002 | 7 | functional | Passed | `IACCM_bDtcDrvrSelnInvld=0` | `IACCM_bDtcDrvrSelnInvld=0` | 4.0 |
| TC-REQ-DTC-002-08 | REQ-DTC-002 | 8 | boundary | Passed | `IACCM_bDtcDrvrSelnInvld=1` | `IACCM_bDtcDrvrSelnInvld=1` | 4.1 |
| TC-REQ-DTC-003-01 | REQ-DTC-003 | 9 | functional | Passed | `IACCM_bDtcDrvrSelnInvld=1` | `IACCM_bDtcDrvrSelnInvld=1` | 4.0 |
| TC-REQ-DTC-003-02 | REQ-DTC-003 | 10 | functional | Passed | `IACCM_bDtcDrvrSelnInvld=1` | `IACCM_bDtcDrvrSelnInvld=1` | 3.8 |
| TC-REQ-DTC-003-03 | REQ-DTC-003 | 11 | functional | Passed | `IACCM_bDtcDrvrSelnInvld=0` | `IACCM_bDtcDrvrSelnInvld=0` | 4.0 |
| TC-REQ-DTC-002-09 | REQ-DTC-002 | 12 | functional | Passed | `IACCM_bDtcDrvrSelnInvld=1` | `IACCM_bDtcDrvrSelnInvld=1` | 4.9 |
| TC-REQ-DTC-003-04 | REQ-DTC-003 | 13 | functional | Passed | `IACCM_bDtcDrvrSelnInvld=0` | `IACCM_bDtcDrvrSelnInvld=0` | 4.0 |
| TC-REQ-DTC-002-10 | REQ-DTC-002 | 14 | functional | Passed | `IACCM_bDtcDrvrSelnInvld=1` | `IACCM_bDtcDrvrSelnInvld=1` | 3.9 |
| TC-REQ-DTC-003-05 | REQ-DTC-003 | 15 | functional | Passed | `IACCM_bDtcDrvrSelnInvld=0` | `IACCM_bDtcDrvrSelnInvld=0` | 4.0 |
| TC-REQ-DTC-002-11 | REQ-DTC-002 | 16 | functional | Passed | `IACCM_bDtcDrvrSelnInvld=1` | `IACCM_bDtcDrvrSelnInvld=1` | 3.9 |
| TC-REQ-DTC-003-06 | REQ-DTC-003 | 17 | functional | Passed | `IACCM_bDtcDrvrSelnInvld=0` | `IACCM_bDtcDrvrSelnInvld=0` | 4.0 |
| TC-REQ-DTC-002-12 | REQ-DTC-002 | 18 | functional | Passed | `IACCM_bDtcDrvrSelnInvld=1` | `IACCM_bDtcDrvrSelnInvld=1` | 4.0 |
| TC-REQ-DTC-003-07 | REQ-DTC-003 | 19 | functional | Passed | `IACCM_bDtcDrvrSelnInvld=0` | `IACCM_bDtcDrvrSelnInvld=0` | 4.0 |
| TC-REQ-DTC-002-13 | REQ-DTC-002 | 20 | functional | Passed | `IACCM_bDtcDrvrSelnInvld=1` | `IACCM_bDtcDrvrSelnInvld=1` | 4.0 |
| TC-REQ-DTC-003-08 | REQ-DTC-003 | 21 | functional | Passed | `IACCM_bDtcDrvrSelnInvld=1` | `IACCM_bDtcDrvrSelnInvld=1` | 4.0 |
| TC-REQ-DTC-003-09 | REQ-DTC-003 | 22 | robustness | Passed | `IACCM_bDtcDrvrSelnInvld=0` | `IACCM_bDtcDrvrSelnInvld=0` | 4.1 |
| TC-REQ-DTC-002-14 | REQ-DTC-002 | 23 | boundary | Passed | `IACCM_bDtcDrvrSelnInvld=0` | `IACCM_bDtcDrvrSelnInvld=0` | 4.0 |
| TC-REQ-DTC-002-15 | REQ-DTC-002 | 24 | boundary | Passed | `IACCM_bDtcDrvrSelnInvld=1` | `IACCM_bDtcDrvrSelnInvld=1` | 4.0 |
| TC-REQ-DTC-003-10 | REQ-DTC-003 | 25 | functional | Passed | `IACCM_bDtcDrvrSelnInvld=0` | `IACCM_bDtcDrvrSelnInvld=0` | 4.9 |
| TC-REQ-DTC-002-16 | REQ-DTC-002 | 26 | boundary | Passed | `IACCM_bDtcDrvrSelnInvld=1` | `IACCM_bDtcDrvrSelnInvld=1` | 4.0 |
| TC-REQ-DTC-003-11 | REQ-DTC-003 | 27 | functional | Passed | `IACCM_bDtcDrvrSelnInvld=0` | `IACCM_bDtcDrvrSelnInvld=0` | 4.0 |

## Failed-Test Diagnostics

None.

## Findings

- **WARNING** `S12-01` ProdHWDeviceType: Production hardware 'Intel->x86-64 (Windows64)' does not match the host; 'Intel->x86-64 (Linux 64)' was set in memory for the SIL run.

## Assumptions

- SIL runs on Linux x86-64; the Windows64 production hardware placeholder is overridden in memory only. This is host validation, not ECU qualification.
- MathWorks SIL wrappers and stub RTE/BSW provide the host interface; production RTE/BSW integration is not tested.
- Simulink rebuilds the code for SIL. C source and headers are compared after stripping comments and normalizing whitespace. ARXML export UUIDs are also excluded; element paths, references and all other content must match.
- Integer/boolean signals use absolute tolerance 0; timestamps allow 1e-9 seconds for floating-point representation.
- Requirement verification is derived from all 27 existing tests and is not written back to the requirement set.
