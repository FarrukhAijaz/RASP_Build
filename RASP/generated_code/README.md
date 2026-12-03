# Generated Code

Stage 11 (AUTOSAR C Code Generation) writes one package per approved model version into `generated_code/<model folder>/`:

- `source/`: generated C source.
- `include/`: generated headers.
- `arxml/`: generated ARXML (component, datatype, interface, implementation).
- `coder_report/`: Embedded Coder code generation report (HTML).
- `rte_stub/`: RTE stub and memory-mapping header used to compile and, in Stage 12, to run the code in SIL.
- `static_analysis/`: clang-tidy output.
- `build.log`: code generation and compiler output.
- `code_generation_manifest.json`: settings, tool versions, file hashes, metrics and check results.

Generated files carry timestamps, so hashes change between runs. Accepted static-analysis findings are listed in `checks/code_generation/approved_findings.json`.
