# Requirements-to-AUTOSAR Simulink Pipeline Build Guide

## 1. Purpose

This document defines the staged workflow for an automated, requirements-driven Simulink pipeline that:

1. Reads software requirements from a text or spreadsheet source.
2. Creates or updates a Simulink model.
3. Creates Simulink Requirements traceability links.
4. Configures the model for AUTOSAR Classic.
5. Runs custom Model Advisor checks.
6. Imports developer-provided tests from Excel.
7. Creates Simulink Test suites, test cases, and harnesses.
8. Executes model-in-the-loop (MIL) tests.
9. Generates AUTOSAR C code with Embedded Coder.
10. Executes software-in-the-loop (SIL) tests.
11. Produces reports and versioned artifacts.
12. Diagnoses failures and applies only approved, reversible auto-corrections.
13. Repeats the affected workflow automatically when requirements change.

The pipeline must execute deterministically and sequentially. Agents may orchestrate, diagnose, and propose corrections, but MATLAB and Simulink APIs must perform the actual engineering operations.

---

## 2. Recommended Technology Stack

| Area | Tool |
|---|---|
| Model development | MATLAB and Simulink |
| Requirements management | Simulink Requirements Toolbox |
| Requirements parsing | MATLAB scripts using `readtable`, `readcell`, and text parsers |
| Model generation | Simulink programmatic API and validated model templates |
| AUTOSAR Classic | AUTOSAR Blockset |
| Model checks | Simulink Check and custom Model Advisor checks |
| Test management | Simulink Test |
| MIL/SIL execution | Simulink Test |
| Code generation | Simulink Coder and Embedded Coder |
| AUTOSAR code generation | Embedded Coder with AUTOSAR Blockset |
| Traceability reports | Simulink Requirements reports and MATLAB Report Generator |
| Version control | Git and Git LFS where required |
| Pipeline execution | Jenkins, GitLab CI, Azure DevOps, or GitHub Actions |
| Interactive workflow UI | Custom web dashboard, MATLAB App, or an n8n-like orchestration UI |
| Agent integration | RASP-owned agents and native stage helpers, transported through a generic MATLAB MCP server; Simulink Agentic Toolkit is not a core runtime prerequisite |

The supported MATLAB/Simulink release must be fixed before implementation because APIs, AUTOSAR features, Model Advisor APIs, and agent tooling are release-dependent.

### Delivery target and current scope

The delivery target is a locally installed VS Code workspace containing RASP's own agents, skills, deterministic MATLAB helpers and gated orchestration. A generic MATLAB MCP server transports approved calls into MATLAB; it does not supply RASP's engineering logic. MathWorks MATLAB/Simulink products and their applicable licenses remain prerequisites. The Simulink Agentic Toolkit is a separate optional development aid, not an ownership or runtime requirement for the core staged pipeline.

This build guide describes the target architecture, not a claim that every capability below is implemented or independently verified. Use [the installation and operational guide](agents/README.md) for supported component specifications, actual entrypoints, tool setup, verified runs and remaining limitations. In particular, a completed deterministic stage run is not proof that all ten live LLM specialists were invoked; the separate decision-model benchmark is not automatically promoted into the native Stage 4 component contract. Local installation does not include cloud hosting or ECU deployment.

---

## 3. High-Level Workflow

```text
Requirements source
  |
  v
Requirements parsing and normalization
  |
  v
Create or update .slreqx
  |
  v
Requirements quality checks
  |
  v
Model creation or model update
  |
  v
Requirements-to-model traceability validation
  |
  v
AUTOSAR Classic configuration
  |
  v
Custom Model Advisor checks
  |
  v
Test Excel validation and import
  |
  v
Simulink Test suite and harness creation
  |
  v
MIL execution
  |
  v
MIL result analysis
  |
  v
Embedded Coder AUTOSAR code generation
  |
  v
SIL harness creation and execution
  |
  v
MIL/SIL comparison
  |
  v
Reports and artifact packaging
```

A mandatory failure stops downstream stages. Warnings are recorded and may be ignored according to project policy.

---

## 4. Pipeline Rules

### 4.1 Gate policy

| Result | Action |
|---|---|
| Passed | Continue to the next stage |
| Warning | Record, report, and continue if allowed |
| Error | Stop the pipeline |
| Failed check | Stop the pipeline |
| Missing traceability | Stop the pipeline |
| Failed mandatory test | Stop the pipeline |
| Agent recommendation | Do not apply automatically unless an approved correction rule exists |

### 4.2 Reproducibility

The same combination of the following must produce the same result:

- Requirements revision
- Model generator revision
- MATLAB/Simulink release
- Pipeline configuration
- Test data
- Source code revision
- Custom check revision

### 4.3 Artifact versioning

Version-control the following:

- Original requirements files
- Generated requirements Excel file
- `.slreqx` files
- Model templates
- Generated model files
- MATLAB scripts
- Custom Model Advisor checks
- Test Excel files
- Simulink Test files
- Pipeline configuration
- Reports and machine-readable results
- ARXML files where required

---

## 5. Stage-by-Stage Implementation

### Stage 0 — Project Initialization

#### Objective

Create the project structure, configuration, logging, and version-control foundation.

#### Inputs

- MATLAB release
- Simulink release
- AUTOSAR configuration rules
- Project naming conventions
- Repository location

#### Actions

1. Create a MATLAB Project.
2. Initialize a Git repository.
3. Create the directory structure shown below.
4. Define a central `pipeline_config.json` or MATLAB configuration structure.
5. Define logging and artifact naming rules.
6. Define the mandatory and warning-only checks.
7. Define the supported model template version.

#### Directory structure

```text
project/
├── requirements/
├── model/
│   ├── template/
│   ├── generated/
│   ├── harnesses/
│   └── configurations/
├── autosar/
│   ├── arxml/
│   └── mappings/
├── tests/
│   ├── test_cases.xlsx
│   ├── test_manager/
│   └── test_data/
├── checks/
│   └── model_advisor/
├── agents/
├── pipeline/
├── reports/
├── logs/
├── artifacts/
└── ci/
```

#### Outputs

- MATLAB Project
- Git repository
- Pipeline configuration
- Directory structure
- Initial project report

#### Exit criteria

- Project opens successfully.
- Required toolboxes are available.
- Git revision is recorded.
- Configuration validates successfully.

---

### Stage 1 — Requirements Ingestion

#### Objective

Parse the source requirements and create a normalized requirements dataset.

#### Inputs

- `.txt`, `.csv`, `.xlsx`, `.json`, or `.xml` requirements file

#### Required requirement fields

| Field | Description |
|---|---|
| Requirement ID | Stable identifier, for example `REQ-POWER-001` |
| Title | Short requirement title |
| Description | Requirement text |
| Type | Functional, safety, diagnostic, interface, or other |
| Priority | High, medium, or low |
| Safety level | If applicable |
| Source | Original file and location |
| Version | Requirements revision |
| Status | Active, changed, deleted, or deprecated |

#### Actions

1. Read the source file using MATLAB.
2. Detect missing or duplicate IDs.
3. Assign IDs only when the source does not provide them.
4. Normalize whitespace, encoding, and line endings.
5. Export the normalized data to Excel or CSV.
6. Calculate a source-file hash.
7. Store the parser version and source revision.

#### Outputs

- `requirements_normalized.xlsx`
- `requirements.json`
- Source hash
- Requirements ingestion report

#### Exit criteria

- All active requirements have stable unique IDs.
- No mandatory fields are missing.
- The normalized file passes schema validation.

---

### Stage 2 — Simulink Requirements Creation and Update

#### Objective

Create or update the `.slreqx` requirements set from the normalized requirements source.

#### Actions

1. Open or create the requirements set.
2. Create one Simulink Requirement object per requirement.
3. Preserve existing objects and links when IDs remain unchanged.
4. Mark removed requirements as deleted or deprecated according to policy.
5. Store source metadata and requirement revision.
6. Save the `.slreqx` file.
7. Generate a requirements import report.

Use Simulink Requirements programmatic APIs, such as `slreq.import` or programmatic requirement creation, according to the selected MATLAB release.

#### Outputs

- `project_requirements.slreqx`
- Requirements import report
- Requirement change report

#### Exit criteria

- Every active source requirement exists in the `.slreqx` file.
- No duplicate requirement IDs exist.
- The `.slreqx` file opens without unresolved objects.

---

### Stage 3 — Requirements Quality and Change Analysis

#### Objective

Determine whether the requirements are sufficiently complete and identify changed requirements.

#### Actions

1. Compare the current source hash with the previous pipeline run.
2. Identify added, modified, deleted, and unchanged requirements.
3. Check for ambiguous or incomplete requirement text.
4. Check for missing acceptance criteria.
5. Check for missing verification method.
6. Classify each requirement as modelable, testable, or requiring review.
7. Create an impacted-requirements list.

#### Outputs

- Requirements quality report
- Changed requirements report
- Impact analysis file

#### Exit criteria

- No mandatory requirements are incomplete.
- All unresolved quality findings are either corrected or explicitly approved.
- The impacted-requirements list is available for later stages.

---

### Stage 4 — Model Creation or Model Update

#### Objective

Create or update the Simulink model using a validated model template and deterministic MATLAB functions.

#### Preferred strategy

Use a template-based model generator. Keep the following in the template:

- Required subsystem hierarchy
- Interface placeholders
- Naming rules
- Data types and buses
- Configuration sets
- AUTOSAR placeholders
- Test harness placeholders
- Required annotations

The agent may create a structured model specification, but a deterministic MATLAB generator should apply the specification.

#### Actions

1. Load the approved model template.
2. Match requirements to model components.
3. Create or update blocks, subsystems, Stateflow objects, parameters, and signals.
4. Apply naming and data-type rules.
5. Create model annotations containing requirement IDs.
6. Save the generated model to a versioned output location.
7. Run model update and compile checks.

#### Outputs

- Generated or updated `.slx` model
- Model-generation manifest
- Model change report
- Model structure report

#### Exit criteria

- The model opens and updates successfully.
- No unresolved references exist.
- No unconnected mandatory interfaces exist.
- The generation manifest maps model changes to requirement IDs.

---

### Stage 5 — Requirements-to-Model Traceability Validation

#### Objective

Validate traceability before Model Advisor checks are executed.

#### Required links

```text
Source requirement
  |
  v
Simulink Requirement object
  |
  v
Model element
  |
  v
Test case
  |
  v
Test result
```

#### Actions

1. Check that every active requirement exists in the requirements set.
2. Check that every implementable requirement links to a model element.
3. Check for broken, stale, or orphan links.
4. Check for model elements that require links but have none.
5. Check whether every testable requirement has a planned test.
6. Check whether changed requirements have been re-linked.
7. Generate a traceability matrix.

#### Outputs

- Requirements-to-model traceability matrix
- Orphan-link report
- Missing-link report
- Traceability status JSON

#### Exit criteria

- All mandatory requirements are linked to model elements.
- No broken links remain.
- Traceability status is `PASSED`.

This stage must complete before Model Advisor execution.

---

### Stage 6 — AUTOSAR Classic Configuration

#### Objective

Configure the functional model as an AUTOSAR Classic-compliant model using AUTOSAR Blockset.

#### Configuration areas

- Software component type
- Ports and interfaces
- Data elements
- Sender-receiver interfaces
- Client-server interfaces
- Runnable entities
- Events and timing
- Internal behavior
- RTE mappings
- Calibration parameters
- Memory sections
- Storage classes
- AUTOSAR data types
- ARXML generation

#### Actions

1. Configure the AUTOSAR model mapping.
2. Configure ports and interfaces.
3. Configure runnable entities and events.
4. Configure timing and sample times.
5. Configure data types and storage classes.
6. Configure code-generation settings.
7. Generate a temporary ARXML output.
8. Validate AUTOSAR mapping and interface consistency.

#### Outputs

- AUTOSAR-configured model
- AUTOSAR mapping report
- Temporary ARXML files
- AUTOSAR configuration manifest

#### Exit criteria

- Model mapping is complete.
- All mandatory ports and runnables are configured.
- No AUTOSAR mapping errors exist.
- ARXML generation succeeds.

---

### Stage 7 — Custom Model Advisor Checks

#### Objective

Run project-specific Model Advisor checks after traceability has passed.

#### Check groups

1. Requirements traceability
2. Model architecture
3. AUTOSAR compliance
4. Naming conventions
5. Data types
6. Sample times and timing
7. Stateflow rules
8. Code-generation compatibility
9. Test readiness
10. Safety and project rules

#### Actions

1. Load the custom Model Advisor configuration.
2. Run the required check groups programmatically.
3. Capture pass, fail, warning, and informational results.
4. Apply only approved automatic fixes.
5. Re-run affected checks after a fix.
6. Save a machine-readable result file.
7. Generate the human-readable Model Advisor report.

#### Result policy

```text
Errors and failed mandatory checks -> stop
Warnings -> record and continue
Informational results -> record only
```

#### Outputs

- Model Advisor HTML or PDF report
- Model Advisor result JSON
- List of warnings
- List of failed checks
- Auto-correction log

#### Exit criteria

- All mandatory checks pass.
- Warnings are recorded.
- No unapproved automatic fix remains unresolved.

---

### Stage 8 — Excel Test Input Validation

#### Objective

Validate developer-provided Excel test data before creating Simulink Test objects.

#### Recommended Excel sheets

- `TestCases`
- `Requirements`
- `Inputs`
- `ExpectedOutputs`
- `Parameters`
- `Timing`
- `Mappings`

#### Minimum test fields

| Field | Description |
|---|---|
| Test ID | Unique test identifier |
| Requirement ID | Requirement verified by the test |
| Input name | Model input signal |
| Input value | Test input value |
| Expected output | Expected result |
| Tolerance | Numeric tolerance where applicable |
| Duration | Test duration |
| Test type | Functional, boundary, robustness, regression, or other |

#### Actions

1. Read the workbook using MATLAB.
2. Validate sheet names and column names.
3. Check unique test IDs.
4. Check that requirement IDs exist.
5. Check that model signals exist.
6. Validate data types, timing, tolerances, and expected values.
7. Create a normalized test dataset.

#### Outputs

- Test validation report
- Normalized test dataset
- Test-to-requirement mapping

#### Exit criteria

- All test records pass schema validation.
- All referenced requirements exist.
- All referenced model signals exist.

---

### Stage 9 — Simulink Test Suite and Harness Creation

#### Objective

Create or update Simulink Test Manager objects from the normalized test dataset.

#### Actions

1. Create or open the test file.
2. Create test suites grouped by requirement or feature.
3. Create test cases and iterations.
4. Create model harnesses.
5. Configure inputs and expected outputs.
6. Configure assessments and tolerances.
7. Link test cases to Simulink Requirements objects.
8. Save the test file and harnesses.

#### Outputs

- Simulink Test file
- Test suites
- Test cases
- Model harnesses
- Test traceability report

#### Exit criteria

- Every mandatory test case is created.
- Every test case maps to a requirement.
- All harnesses open and compile.

---

### Stage 10 — Model-in-the-Loop Testing

#### Objective

Execute the requirements-based tests against the Simulink model.

#### Actions

1. Configure the model for MIL execution.
2. Execute all affected tests.
3. Execute the complete regression suite for release builds.
4. Capture test results and simulation logs.
5. Compare actual and expected outputs.
6. Link test results to requirements.
7. Generate the MIL report.

#### Outputs

- MIL test results
- MIL report
- Failed-test diagnostics
- Requirement verification status

#### Exit criteria

- All mandatory MIL tests pass.
- No test is silently skipped.
- Failed tests are either corrected and re-run or formally approved.

---

### Stage 11 — AUTOSAR C Code Generation

#### Objective

Generate AUTOSAR-compatible C code using Embedded Coder.

#### Actions

1. Load the approved model and configuration set.
2. Validate code-generation settings.
3. Configure Embedded Coder and AUTOSAR target settings.
4. Generate C code and ARXML.
5. Run code-generation reports.
6. Capture compiler and build output.
7. Store generated code under a versioned artifact directory.
8. Run static analysis if available.

#### Outputs

```text
generated_code/
├── source/*.c
├── include/*.h
├── arxml/*.arxml
├── coder_report/
├── build.log
└── code_generation_manifest.json
```

#### Exit criteria

- Code generation succeeds.
- ARXML generation succeeds.
- No code-generation errors exist.
- Required static analysis checks pass or are explicitly approved.

---

### Stage 12 — Software-in-the-Loop Testing

#### Objective

Execute the same requirements-based tests against generated code.

#### Actions

1. Create or update the SIL harness.
2. Build the generated code for SIL execution.
3. Reuse MIL test inputs and expected results.
4. Execute SIL tests.
5. Compare MIL and SIL outputs.
6. Check numerical tolerances.
7. Diagnose differences.
8. Generate the SIL and MIL/SIL equivalence reports.

#### Outputs

- SIL results
- MIL/SIL comparison report
- Build log
- Failed-test diagnostics

#### Exit criteria

- All mandatory SIL tests pass.
- MIL/SIL differences are within approved tolerances.
- No unexplained numerical or functional differences exist.

---

### Stage 13 — Final Reporting and Artifact Packaging

#### Objective

Create the final delivery package with complete evidence.

#### Required reports

- Requirements ingestion report
- Requirements change report
- Requirements quality report
- Requirements traceability matrix
- Model-generation report
- AUTOSAR mapping report
- Model Advisor report
- Test import report
- MIL test report
- Code-generation report
- SIL test report
- MIL/SIL equivalence report
- Warning and exception report
- Auto-correction report
- Pipeline execution summary

#### Final manifest

```json
{
  "pipelineStatus": "PASSED",
  "requirementsRevision": "abc123",
  "modelRevision": "def456",
  "matlabRelease": "R20XXx",
  "totalRequirements": 0,
  "tracedRequirements": 0,
  "totalMilTests": 0,
  "milPassed": 0,
  "totalSilTests": 0,
  "silPassed": 0,
  "modelAdvisorErrors": 0,
  "modelAdvisorWarnings": 0,
  "artifacts": []
}
```

#### Exit criteria

- All required reports exist.
- All artifact checksums are recorded.
- Final status is reproducible.
- Package is published to the artifact repository.

---

## 6. Agent Design

### 6.1 Supervisor Agent

The supervisor controls stage order and enforces gates.

```text
Requirements Agent
  |
Traceability Agent
  |
Model Generation Agent
  |
AUTOSAR Agent
  |
Model Advisor Agent
  |
Test Agent
  |
MIL Agent
  |
Code Generation Agent
  |
SIL Agent
  |
Reporting Agent
```

Each agent must have:

- Defined input schema
- Defined output schema
- Restricted MATLAB and Simulink functions
- Validation function
- Retry limit
- Execution log
- Checkpoint
- Rollback mechanism
- Success or failure status

### 6.2 Auto-correction policy

The current implementation has **no approved automatic correction rules**. The items below are potential future rule categories, not permission to apply them automatically. Each rule needs explicit scope, approval and regression evidence before activation.

Potential correction categories include:

- Missing requirement links
- Naming violations
- Missing test harnesses
- Missing report directories
- Known Model Advisor fixes
- Regeneration of derived artifacts
- Test-suite organization

Human review should normally be required for:

- Functional model logic
- Requirement interpretation
- Timing behavior
- Numerical algorithm changes
- AUTOSAR interface redesign
- Safety behavior
- Calibration behavior
- MIL/SIL mismatches

### 6.3 Correction loop

```text
Detect failure
  |
Classify failure
  |
Select approved correction rule
  |
Apply change to temporary branch or model copy
  |
Re-run affected checks
  |
Re-run mandatory regression tests
  |
Accept only if all gates pass
```

Every correction must record the before state, after state, reason, agent, checks rerun, tests rerun, and final status.

---

## 7. Interactive Pipeline Architecture

### 7.1 Recommended approach

Do not make n8n execute individual Simulink block operations directly. Use an orchestration layer that calls MATLAB pipeline stages as controlled jobs.

Recommended architecture:

```text
Interactive workflow UI
  |
  v
Pipeline API or job queue
  |
  v
MATLAB batch worker / MATLAB Production Server / CI runner
  |
  v
MATLAB and Simulink APIs
  |
  v
Artifacts, logs, reports, and status database
```

Each visual node represents a complete, versioned stage rather than an individual Simulink command.

### 7.2 Option A — n8n as the interactive orchestrator

Use n8n for:

- Starting a pipeline from a form, webhook, or Git event
- Passing configuration values
- Calling a MATLAB job endpoint
- Waiting for completion
- Reading status JSON
- Routing pass/fail results
- Sending notifications
- Publishing report links

Use MATLAB/Simulink for:

- Requirements import
- `.slreqx` creation
- Model generation
- AUTOSAR configuration
- Model Advisor execution
- Simulink Test execution
- Code generation
- SIL execution
- Report generation

A typical n8n workflow is:

```text
Webhook or Git Trigger
  |
Validate project configuration
  |
Start MATLAB requirements job
  |
Wait for job completion
  |
Check stage result
  |
Start model and traceability job
  |
Check gate
  |
Start Model Advisor job
  |
Check gate
  |
Start MIL job
  |
Check gate
  |
Start code-generation job
  |
Start SIL job
  |
Package reports
  |
Notify team and publish artifacts
```

n8n is suitable for orchestration and notifications, but it is not the primary Simulink execution environment.

### 7.3 Option B — Custom n8n-like web application

For a product-quality interactive interface, build a web application with:

- React or Vue frontend
- Node.js, Python, or .NET backend
- PostgreSQL for run metadata
- Redis or a job queue for execution
- MATLAB Production Server or MATLAB Engine integration
- WebSocket or Server-Sent Events for live status
- Object storage for reports and generated artifacts

The user interface can show:

```text
[Requirements] -> [Traceability] -> [Model] -> [Advisor] -> [MIL] -> [Code] -> [SIL] -> [Reports]
```

Each node should display:

- Status
- Start and end time
- Current attempt
- Warnings
- Errors
- Artifact links
- Logs
- Gate decision
- Rerun button
- Approval button, where applicable

### 7.4 Option C — MATLAB App Designer dashboard

For an internal engineering tool, MATLAB App Designer is the fastest approach. It can provide:

- Project selection
- Requirements file selection
- Test Excel selection
- Pipeline start and stop controls
- Stage progress display
- Live log display
- Report links
- Model opening buttons
- Failed-test diagnostics
- Approval controls for warnings and corrections

This is the simplest first user interface if the users are MATLAB/Simulink engineers.

### 7.5 Option D — CI/CD pipeline as the execution backend

Use Jenkins, GitLab CI, Azure DevOps, or GitHub Actions for reliable execution. The visual workflow is represented by pipeline stages:

```yaml
stages:
  - requirements
  - traceability
  - model
  - autosar
  - model_advisor
  - mil
  - code_generation
  - sil
  - reporting
```

The CI system provides:

- Versioned execution
- Build agents
- Logs
- Credentials
- Artifact storage
- Approval gates
- Scheduled runs
- Git-triggered runs

This is recommended for release and regression execution.

---

## 8. Recommended Implementation Choice

Use a hybrid architecture:

```text
Frontend: n8n initially, custom dashboard later
Orchestration: n8n or CI/CD
Execution: MATLAB batch or MATLAB Production Server
Engineering actions: MATLAB and Simulink APIs
Storage: Git plus artifact repository
Reports: HTML, PDF, JSON, and Excel
```

### Initial prototype

Use:

- MATLAB App Designer or n8n
- MATLAB batch scripts
- Git
- Local or dedicated Windows Simulink worker
- JSON status files
- HTML reports

### Production version

Use:

- React/Vue dashboard
- Jenkins, GitLab CI, or Azure DevOps
- MATLAB Production Server or controlled MATLAB workers
- PostgreSQL for run metadata
- Object storage for artifacts
- WebSocket live status
- Approval and audit workflow

---

## 9. Stage Interface Contract

Every stage should expose the same contract.

### Input

```json
{
  "runId": "RUN-2026-0001",
  "projectRoot": "...",
  "requirementsFile": "...",
  "testFile": "...",
  "modelFile": "...",
  "previousManifest": "...",
  "configuration": "..."
}
```

### Output

```json
{
  "runId": "RUN-2026-0001",
  "stage": "TRACEABILITY",
  "status": "PASSED",
  "errors": [],
  "warnings": [],
  "artifacts": [
    "reports/traceability.html",
    "artifacts/traceability.json"
  ],
  "metrics": {
    "requirements": 25,
    "traced": 25,
    "untraced": 0
  },
  "nextStage": "AUTOSAR_CONFIGURATION"
}
```

This common contract allows n8n or a custom dashboard to execute any stage consistently.

---

## 10. Requirements Change Trigger

When a requirements file changes:

1. Detect the Git or file-system change.
2. Recalculate the source hash.
3. Identify changed requirement IDs.
4. Update the `.slreqx` file.
5. Generate the impact analysis.
6. Update affected model components.
7. Re-run requirements traceability.
8. Re-run Model Advisor.
9. Re-run affected MIL tests.
10. Run the complete regression suite for a release build.
11. Regenerate AUTOSAR code and ARXML.
12. Re-run SIL tests.
13. Publish updated reports.

A dependency graph should map:

```text
Requirement -> Model element -> Model Advisor checks -> Test cases -> Generated component -> SIL tests
```

---

## 11. Minimum Viable Build Plan

### Milestone 1 — Deterministic requirements flow

- Parse a text file.
- Generate normalized Excel.
- Create `.slreqx`.
- Generate a simple model from a template.
- Create requirement-to-model links.

### Milestone 2 — Verification flow

- Add traceability gate.
- Add custom Model Advisor checks.
- Import test cases from Excel.
- Create Simulink Test harnesses.
- Run MIL tests.

### Milestone 3 — AUTOSAR and SIL flow

- Configure AUTOSAR Blockset.
- Generate C code and ARXML.
- Create SIL tests.
- Run MIL/SIL comparison.

### Milestone 4 — Pipeline and reporting

- Add stage contracts.
- Add logs and checkpoints.
- Add JSON status files.
- Add HTML/PDF reports.
- Add Git-triggered execution.

### Milestone 5 — Interactive interface

- Build the n8n workflow or MATLAB App Designer interface.
- Add live stage status.
- Add artifact links.
- Add retry and approval actions.

### Milestone 6 — Agent assistance

- Add supervisor agent.
- Add failure-diagnosis agent.
- Add restricted correction rules.
- Add audit logging and rollback.

---

## 12. Key Design Principle

The project should be built as a **deterministic MATLAB/Simulink engineering pipeline with an interactive orchestration layer**. Use the visual interface to show and control the workflow, but keep all model, requirements, testing, AUTOSAR, and code-generation operations inside version-controlled MATLAB functions. This provides the n8n-like experience while preserving Simulink tool compatibility, reproducibility, auditability, and engineering control.


Once you are finished create a folder with all the necessary files that is needed for the agents skills so i cna publish an open source branch with readme isntructions and agent installation for vs code or claude or gpt etc so people can use these skills that we have developed for our agents 