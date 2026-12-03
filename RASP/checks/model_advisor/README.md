# Custom Model Advisor Checks

RASP checks for Stage 7. `sl_customization.m` registers them with the Model Advisor under the group **RASP**.
`rasp_check_catalog.json` is the single list of checks; each check id maps to an evaluator `rasp_eval_<group>.m`.
`rasp_ma_callback.m` runs an evaluator and reports its findings to the Model Advisor.

- **Severity** comes from `checkPolicy.checkGroups` in `pipeline/pipeline_config.json`: a failed check in a
  mandatory group fails Stage 7; in a warning group it is only recorded.
- **Fixes**: checks never change the model. `approved_fixes.json` lists fixes approved for automatic use (empty);
  everything else is reported as a recommendation in `artifacts/stage7/auto_correction_log.json`.
- **Context**: `pipeline/stage7_model_advisor_checks/run_model_advisor_checks.m` prepares the shared inputs
  (compiled types, ARXML summary, fresh ARXML build) and passes them through `RASP_MA_CONTEXT`.
- **ARXML reproducibility** ignores the generation time and element UUIDs, which change on every build.

Development-only native entrypoint, from an owned reviewed development copy: `matlab -batch "run('pipeline/stage7_model_advisor_checks/run_model_advisor_checks.m')"`. It bypasses supervisor isolation/checkpoints; use the [operator workflow](../../agents/README.md) for approved agent-driven execution, not direct execution in approved source.

| Check | Group | Title |
|---|---|---|
| `rasp.trace.links_complete` | requirementsTraceability | RASP: Requirement links are complete and current |
| `rasp.trace.requirement_coverage` | requirementsTraceability | RASP: Every active requirement is implemented |
| `rasp.arch.structure_matches_manifest` | modelArchitecture | RASP: Model structure matches the generation manifest |
| `rasp.arch.connectivity` | modelArchitecture | RASP: No unconnected ports or lines |
| `rasp.autosar.target_and_schema` | autosarCompliance | RASP: AUTOSAR target and schema version |
| `rasp.autosar.ports_runnables_match_spec` | autosarCompliance | RASP: AUTOSAR ports, runnables and timing event match the specification |
| `rasp.autosar.arxml_current` | autosarCompliance | RASP: ARXML files are present and current |
| `rasp.naming.signal_prefixes` | namingConventions | RASP: Interface signal names keep upstream prefixes |
| `rasp.naming.identifiers` | namingConventions | RASP: Model identifiers are valid C identifiers |
| `rasp.naming.project_names` | namingConventions | RASP: Project file and requirement names follow the convention |
| `rasp.types.interface_and_parameter_types` | dataTypes | RASP: Interface and parameter data types match the specification |
| `rasp.types.no_floating_point` | dataTypes | RASP: No floating-point signals |
| `rasp.timing.fixed_step_discrete` | sampleTimesAndTiming | RASP: Fixed-step discrete solver at the base step |
| `rasp.timing.sample_times_consistent` | sampleTimesAndTiming | RASP: Sample times are consistent |
| `rasp.stateflow.chart_completeness` | stateflowRules | RASP: Stateflow charts are complete |
| `rasp.stateflow.requirement_ids` | stateflowRules | RASP: Stateflow states and transitions name their requirements |
| `rasp.codegen.model_configuration` | codeGenerationCompatibility | RASP: Model configuration supports code generation |
| `rasp.codegen.build_reproduces_arxml` | codeGenerationCompatibility | RASP: Code generation builds and reproduces the ARXML |
| `rasp.test.interface_testable` | testReadiness | RASP: Interface is ready for testing |
| `rasp.test.planned_tests` | testReadiness | RASP: Test workbook is available |
| `rasp.safety.prohibited_constructs` | safetyAndProjectRules | RASP: No unsafe constructs |
| `rasp.safety.provenance` | safetyAndProjectRules | RASP: Model provenance is consistent |
