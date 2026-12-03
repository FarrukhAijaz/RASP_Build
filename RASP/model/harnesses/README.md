# Model Harnesses

`DtcHarness.slx` is the externally saved Simulink Test harness for `iacc_dtc_manager`, created in
Stage 9. The folder must be on the MATLAB path before loading the harness or running its tests
(otherwise input mapping fails with a misleading data-type message).

Creating the harness also writes `iacc_dtc_manager_harnessInfo.xml` into the model folder under
`model/autosar/`; the model `.slx` itself is not modified.
