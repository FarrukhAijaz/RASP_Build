# Stage 12 — Software-in-the-Loop Testing

Development-only native entrypoint, from the repository root of an owned reviewed development copy. It bypasses supervisor isolation/checkpoints; use the [operator workflow](../../agents/README.md) for approved agent-driven execution rather than running directly in approved source. Generic MATLAB MCP stages require the canonical dedicated-session dispatcher protocol, not direct calls to this runner; batch remains default and SATK is not required.

```sh
matlab -batch "run('pipeline/stage12_software_in_the_loop_testing/run_sil_testing.m')"
```

`RASP_RUN_ID` optionally overrides the run identifier. Stage 12 always runs the complete suite (ALL).

The runner checks Stage 10/11 success, the approved model hashes and every Stage 11 package file hash. It configures the existing Test Manager cases for SIL in memory, builds in a temporary directory, and exports native results. An independent top-model SIL simulation replays the same input Dataset and expected results; its 81-cycle timeline is compared against the Stage 10 MIL log using `checks/sil/mil_sil_tolerances.json`.

Top-model SIL is used for the independent replay because the model-reference SIL build does not link the required AUTOSAR `Rte_CData_*` calibration functions. The existing harness remains unchanged and is still used by Test Manager. The optional SIL argument in Stage 10's shared reference helper selects the top model; default calls preserve the original MIL harness path.

The explicit `checks/sil/host_validation_profile.json` selects Linux x86-64 HOST_SIL with `inMemoryOnly: true`. The profile can override the saved Windows64 placeholder for host validation only; it neither changes the saved model nor accepts a production ECU target. Missing profiles preserve legacy Linux configuration with an actionable warning. Malformed, incomplete, persistent or unsupported profiles fail instead of silently falling back. Profile selection is operating information; MathWorks RTE/BSW stubs and the lack of ECU qualification remain prominent delivery limitations.

The shared reference helper supplies the Dataset through `SimulationInput.setExternalInput` without a global `ds` variable. Remaining captured runtime warnings affect native warning status and remain in the build log; they are not added to the unrelated-plugin allowlist.

C source and headers must match Stage 11 after comment/whitespace normalization. ARXML must match after also excluding regenerated export UUIDs; element paths and references remain part of the comparison.

Outputs are in `artifacts/stage12/`, `tests/test_results/sil_results.mldatx` and the two Stage 12 reports under `reports/`. The runner verifies unchanged model, harness, test file, input MAT file and MIL log. Failed gates or unexplained differences produce FAILED, an empty nextStage, persistent diagnostics and a nonzero process exit code. Successful host verification advances to final reporting and artifact packaging. Its decision is PASSED when no errors or actionable warnings remain, WARNING when warnings remain, and FAILED when errors exist. Native status and reports retain separate operating information and delivery limitations; PASSED is not ECU qualification.
