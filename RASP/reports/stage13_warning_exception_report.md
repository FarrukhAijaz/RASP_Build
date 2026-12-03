# Warning and Exception Report

Warnings are retained; host SIL validation is not ECU qualification. No test failure waiver is applied.

## artifacts/stage4/stage4_status.json

- Assumption: IP_* input signals are uint8; IACCM_bDtcDrvrSelnInvld is boolean (b-prefix).
- Assumption: Base execution step is 0.01 s (placeholder until the ECU task rate is confirmed).
- Assumption: The debounce counter counts execution cycles (1 count per step); the debounce_cycle_time note in the component description is not modelled yet.
- Assumption: No min/max range is declared on IP_* signals until the signal specification is available.

## artifacts/stage5/traceability_status.json

None.


## artifacts/stage6/stage6_status.json

- assumption: AUTOSAR Classic schema version R22-11 (the Simulink default) is used until the target BSW/RTE release is confirmed.
- assumption: Port, interface and data element names equal the signal names; interfaces are Sender-Receiver (no Client-Server or mode interfaces are required by this component).
- assumption: Inports use implicit receive and the outport uses implicit send; explicit RTE access is not required by the requirements.
- assumption: The component has one initialize runnable and one periodic runnable triggered by a timing event at the 0.01 s base step (placeholder until the ECU task rate is confirmed).
- assumption: Dictionary parameters are exposed as internal calibration parameters (AUTOSAR.Parameter, InternalCalPrm, read-write calibration access); no memory sections or SwAddrMethods beyond the AUTOSAR defaults are defined.

## artifacts/stage7/stage7_status.json

- assumption: Floating-point data types (double, single) are prohibited for this component because the interface and calibration values are integer or boolean.
- assumption: A missing tests/test_cases.xlsx is a warning here; the workbook is supplied and validated before Stage 8.
- assumption: No automatic fix is approved (checks/model_advisor/approved_fixes.json is empty), so findings are reported with recommendations only.
- assumption: Signal and calibration names must start with the upstream prefixes IP_ or IACCM_ (pipeline_config.json signalPrefixPolicy).

## artifacts/stage8/stage8_status.json

- assumption: The workbook uses the Simulink Test Excel scenario layout (sheet Scenario_<n>, 8 header rows, data from row 9); this single-sheet layout replaces the multi-sheet layout suggested in Script.md.
- assumption: Test lines run top to bottom as one continuous timeline from the model's initial state; state persists between lines.
- assumption: Repeat is the number of base-rate cycles (0.01 s each, model_spec.json baseSampleTime) a line is held; duration = Repeat x base sample time.
- assumption: Expected outputs are asserted on the last cycle of each line with tolerance 0, because all signals are integer or boolean and the format has no tolerance column.
- assumption: The Trace column holds the test ID (TC-<REQ-ID>-<NN>); the requirement is encoded in it. The test type is the Notes prefix before the first colon (Functional, Boundary, Robustness, Regression, Other).
- assumption: Data type limits come from the model port data types (uint8 0..255, boolean 0/1); the AUTOSAR spec is used when a port inherits its type.

## artifacts/stage9/stage9_status.json

- assumption: Each dataset test ID becomes one simulation test case on the shared harness. A case replays the scenario timeline from the model's initial state up to the end of its own line (StopTime), so state persists as in the workbook and every case is independent.
- assumption: Inputs are taken from MAT files generated from the Stage 8 normalized dataset (tests/test_data/<scenario>_inputs.mat, one uint8 sample per base-rate cycle, mapped by port order) because Test Manager cannot read the Script.md-style Scenario sheet signal names directly.
- assumption: Expected outputs are asserted by a custom criteria callback on the last sample of the line (tolerance 0, exact), and the last sample time is checked to catch an early stop. Baseline criteria are not used because they are valid only for baseline tests.
- assumption: No test iterations are created; the workbook defines no parameter sweeps.
- assumption: Creating the external harness adds iacc_dtc_manager_harnessInfo.xml next to the model; the model, its .slmx and .sldd stay byte-identical.
- assumption: Requirement links are stored in tests/test_manager/iacc_dtc_manager_tests~mldatx.slmx. Tests are created here and executed in Stage 10.

## artifacts/stage10/stage10_status.json

- assumption: Normal simulation mode (model-in-the-loop) is forced for every test case in memory; the saved test file keeps its Stage 9 settings and is verified byte-identical after the run.
- assumption: Pass or fail comes from Test Manager (custom criteria, exact match, tolerance 0). An independent single-pass simulation of the whole scenario supplies the recorded actual values and must agree with every Test Manager outcome.
- assumption: Requirement verification status is derived from the results of the linked tests (Verified: all tests of the requirement passed; Failed: any failed; Not run: a test did not execute); it is not written back to the requirement set.
- assumption: Release builds must run with RASP_MIL_SCOPE=ALL (default). AFFECTED runs report the unselected tests explicitly as NOT_SELECTED.
- assumption: No failed test has an approved waiver; any failure stops the pipeline (no approvals file exists).

## artifacts/stage11/stage11_status.json

- C11-07 at Polyspace: Polyspace Bug Finder is not licensed; gcc strict warnings and clang-tidy (clang-analyzer, bugprone, cert) were used instead.
- assumption: Code is generated with Embedded Coder and AUTOSAR Blockset on a temporary copy of the model folder; the approved model file is verified byte-identical afterwards. GenCodeOnly, GenerateReport and ReqsInCode are switched on in memory only so that the report and requirement comments are produced.
- assumption: The hardware target is the model's saved device type (Intel->x86-64 (Windows64)); it is a placeholder and must be set to the real ECU before the code is deployed.
- assumption: Compilation uses the stub BSW headers (Platform_Types.h, Std_Types.h, Compiler.h) and the RTE stub that ship with AUTOSAR Blockset; the real RTE and BSW of the target ECU replace them at integration.
- assumption: C99 is assumed as the language standard for the compile check; no project coding standard (for example MISRA C) is configured yet.
- assumption: Generated files carry a generation timestamp and model checksum, so their hashes differ between runs; the manifest records the hashes of this run.
- assumption: No approvals file lists accepted static-analysis findings; any finding stops the pipeline.

## artifacts/stage12/stage12_status.json

- S12-01: Production hardware 'Intel->x86-64 (Windows64)' does not match the host; 'Intel->x86-64 (Linux 64)' was set in memory for the SIL run.
- assumption: SIL runs on Linux x86-64; the Windows64 production hardware placeholder is overridden in memory only. This is host validation, not ECU qualification.
- assumption: MathWorks SIL wrappers and stub RTE/BSW provide the host interface; production RTE/BSW integration is not tested.
- assumption: Simulink rebuilds the code for SIL. C source and headers are compared after stripping comments and normalizing whitespace. ARXML export UUIDs are also excluded; element paths, references and all other content must match.
- assumption: Integer/boolean signals use absolute tolerance 0; timestamps allow 1e-9 seconds for floating-point representation.
- assumption: Requirement verification is derived from all 27 existing tests and is not written back to the requirement set.

## Early-stage evidence

Stages 0–3 use report-based gates. See the included initial project, ingestion, import and quality reports for defaulted fields and exit criteria.
