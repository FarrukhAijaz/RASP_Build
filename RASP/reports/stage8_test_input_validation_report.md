# Stage 8 Test Input Validation Report

- Run: RUN-2026-0001
- Generated: 2026-10-20T14:41:49
- Status: **WARNING**
- Workbook: `tests/test_cases.xlsx` (SHA-256 `7f3c3379ee2d2e9a3487b706d3700ca48b0cb6a15bf12d632aedbd3cc6868e7d`)
- Model: `model/autosar/iacc_dtc_manager_v0.1.0_60f91f56/iacc_dtc_manager.slx` (SHA-256 `e7ab2f31c722a6ffbae4050df9ec5f1084210c839e049b3628d5ce2545881acd`, unchanged by this run)
- Sheets: 1, test lines: 27, total cycles: 81 (0.81 s at 0.010 s per cycle)
- Requirements covered: 2; checks: 25; errors: 0; warnings: 0

## Checks

| Check | Description | Result | Errors | Warnings |
|---|---|---|---|---|
| `schema.sheet_names` | Sheet names match Scenario_<n> | PASS | 0 | 0 |
| `schema.header_rows` | Header block follows the Simulink Test Excel layout | PASS | 0 | 0 |
| `schema.no_unlabelled_columns` | No unlabelled signal columns | PASS | 0 | 0 |
| `schema.source_row` | Source row matches the Inputs / Expected Outputs group header | PASS | 0 | 0 |
| `signals.has_inputs_and_outputs` | Sheet has input and expected-output columns | PASS | 0 | 0 |
| `signals.unique_names` | Signal names are unique per sheet | PASS | 0 | 0 |
| `schema.port_index` | PortIndex is a unique, contiguous integer per group | PASS | 0 | 0 |
| `schema.interpolation` | Interpolation is zoh for all signals | PASS | 0 | 0 |
| `signals.exist_in_model` | Every signal column exists as a root port of the model | PASS | 0 | 0 |
| `signals.port_index_matches_model` | PortIndex equals the model port number | PASS | 0 | 0 |
| `signals.match_autosar_spec` | Signal names match autosar_spec.json | PASS | 0 | 0 |
| `signals.all_inputs_covered` | Every model input has a test column | PASS | 0 | 0 |
| `records.no_blank_rows` | No blank rows inside the data block | PASS | 0 | 0 |
| `records.not_empty` | Sheet has at least one test line | PASS | 0 | 0 |
| `records.requirement_exists` | Referenced requirements exist and are Active | PASS | 0 | 0 |
| `records.notes` | Notes carry a test description | PASS | 0 | 0 |
| `records.values` | Values are finite integers within the signal data type | PASS | 0 | 0 |
| `records.timing` | Timing is consistent with the base sample time | PASS | 0 | 0 |
| `records.test_line` | Test Line is a unique, contiguous integer | PASS | 0 | 0 |
| `records.trace_format` | Trace matches TC-<REQ-ID>-<NN> | PASS | 0 | 0 |
| `records.unique_test_ids` | Test IDs are unique | PASS | 0 | 0 |
| `records.repeat` | Repeat is a positive integer | PASS | 0 | 0 |
| `records.test_type` | Notes start with a recognised test type | PASS | 0 | 0 |
| `records.total_cycles` | Total cycles are within the sanity limit | PASS | 0 | 0 |
| `coverage.requirements_tested` | Every Active requirement has at least one test | PASS | 0 | 0 |

## Findings

None.

## Test-to-Requirement Mapping

| Requirement | Tests | Types | Test IDs |
|---|---|---|---|
| REQ-DTC-002 | 16 | boundary, functional, robustness | TC-REQ-DTC-002-01, TC-REQ-DTC-002-02, TC-REQ-DTC-002-03, TC-REQ-DTC-002-04, TC-REQ-DTC-002-05, TC-REQ-DTC-002-06, TC-REQ-DTC-002-07, TC-REQ-DTC-002-08, TC-REQ-DTC-002-09, TC-REQ-DTC-002-10, TC-REQ-DTC-002-11, TC-REQ-DTC-002-12, TC-REQ-DTC-002-13, TC-REQ-DTC-002-14, TC-REQ-DTC-002-15, TC-REQ-DTC-002-16 |
| REQ-DTC-003 | 11 | functional, robustness | TC-REQ-DTC-003-01, TC-REQ-DTC-003-02, TC-REQ-DTC-003-03, TC-REQ-DTC-003-04, TC-REQ-DTC-003-05, TC-REQ-DTC-003-06, TC-REQ-DTC-003-07, TC-REQ-DTC-003-08, TC-REQ-DTC-003-09, TC-REQ-DTC-003-10, TC-REQ-DTC-003-11 |

## Scenarios

| Scenario | Lines | Cycles | Duration (s) | Inputs | Expected outputs |
|---|---|---|---|---|---|
| Scenario_1 | 27 | 81 | 0.81 | IP_stACCDrvrSelnSts, IP_stIACC1DrvrSelnSts, IP_stIACC2DrvrSelnSts, IP_stISADrvrSeln, IP_stCrsCtrlActv | IACCM_bDtcDrvrSelnInvld |

## Assumptions

- The workbook uses the Simulink Test Excel scenario layout (sheet Scenario_<n>, 8 header rows, data from row 9); this single-sheet layout replaces the multi-sheet layout suggested in Script.md.
- Test lines run top to bottom as one continuous timeline from the model's initial state; state persists between lines.
- Repeat is the number of base-rate cycles (0.01 s each, model_spec.json baseSampleTime) a line is held; duration = Repeat x base sample time.
- Expected outputs are asserted on the last cycle of each line with tolerance 0, because all signals are integer or boolean and the format has no tolerance column.
- The Trace column holds the test ID (TC-<REQ-ID>-<NN>); the requirement is encoded in it. The test type is the Notes prefix before the first colon (Functional, Boundary, Robustness, Regression, Other).
- Data type limits come from the model port data types (uint8 0..255, boolean 0/1); the AUTOSAR spec is used when a port inherits its type.
