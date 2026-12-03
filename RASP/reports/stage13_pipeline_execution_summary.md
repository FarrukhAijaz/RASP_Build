# Pipeline Execution Summary

- Source HEAD: `52891db8547edae63e55c5cb1bd92d85e6a0212f`
- Requirements revision: `2f6fb94ddb108ce8e7fceec36d3ada6d43cafcc0`
- Model revision: `8b9ce2f64a8fe216cf480e8da62d0d81337826ef`
- MATLAB: R2024b

| Stage | Status |
|---|---|
| 0–3 | PASSED (report-based gates) |
| MODEL_CREATION | WARNING |
| TRACEABILITY | PASSED |
| AUTOSAR_CONFIGURATION | WARNING |
| MODEL_ADVISOR_CHECKS | WARNING |
| TEST_INPUT_VALIDATION | WARNING |
| SIMULINK_TEST_SUITE_AND_HARNESS_CREATION | WARNING |
| MODEL_IN_THE_LOOP_TESTING | WARNING |
| AUTOSAR_C_CODE_GENERATION | WARNING |
| SOFTWARE_IN_THE_LOOP_TESTING | WARNING |

## Verified results

- SIL: 27/27 passed; 81 MIL/SIL cycles; 0 differing signals.

## Source snapshot

The package includes working-tree bytes, not Git LFS pointer files. Uncommitted changes are recorded in the manifest; Git revisions identify the baseline, not the complete snapshot.

 M pipeline/stage10_model_in_the_loop_testing/run_reference_simulation.m
 M tests/test_results/README.md
?? artifacts/stage12/failed_test_diagnostics.json
?? artifacts/stage12/mil_sil_comparison.csv
?? artifacts/stage12/mil_sil_comparison.json
?? artifacts/stage12/requirement_verification_status.csv
?? artifacts/stage12/requirement_verification_status.json
?? artifacts/stage12/sil_build.log
?? artifacts/stage12/sil_simulation_log.csv
?? artifacts/stage12/sil_test_results.csv
?? artifacts/stage12/sil_test_results.json
?? artifacts/stage12/stage12_status.json
?? checks/sil/README.md
?? checks/sil/mil_sil_tolerances.json
?? logs/stage12_RUN-2026-0001_20261020_195832.log
?? pipeline/stage12_software_in_the_loop_testing/README.md
?? pipeline/stage12_software_in_the_loop_testing/compare_generated_code.m
?? pipeline/stage12_software_in_the_loop_testing/compare_mil_sil.m
?? pipeline/stage12_software_in_the_loop_testing/evaluate_sil_results.m
?? pipeline/stage12_software_in_the_loop_testing/run_sil_testing.m
?? pipeline/stage12_software_in_the_loop_testing/write_stage12_outputs.m
?? reports/stage12_mil_sil_equivalence_report.md
?? reports/stage12_sil_report.md
?? tests/test_results/sil_results.mldatx

## Publication

Published locally outside RASP. The archive is reproducible for unchanged inputs and packaging code. Every included file is SHA-256 verified after extraction. The manifest excludes itself; its checksum is recorded separately to avoid a circular checksum. No remote publication or ECU qualification is claimed.
