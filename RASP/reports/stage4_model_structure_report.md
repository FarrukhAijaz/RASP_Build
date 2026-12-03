# Stage 4 Model Structure Report

- Model: `model/generated/iacc_dtc_manager_v0.1.0_60f91f56/iacc_dtc_manager.slx`
- Data dictionary: `iacc_dtc_manager_data.sldd`
- Base sample time: 0.01 s

## Interface

| Direction | Signal | Data type | Requirements |
|---|---|---|---|
| input | `IP_stACCDrvrSelnSts` | uint8 | REQ-DTC-002, REQ-DTC-003 |
| input | `IP_stIACC1DrvrSelnSts` | uint8 | REQ-DTC-002, REQ-DTC-003 |
| input | `IP_stIACC2DrvrSelnSts` | uint8 | REQ-DTC-002, REQ-DTC-003 |
| input | `IP_stISADrvrSeln` | uint8 | REQ-DTC-002, REQ-DTC-003 |
| input | `IP_stCrsCtrlActv` | uint8 | REQ-DTC-002, REQ-DTC-003 |
| output | `IACCM_bDtcDrvrSelnInvld` | boolean | REQ-DTC-002, REQ-DTC-003 |

## Parameters (data dictionary)

| Name | Type | Value | Requirements |
|---|---|---|---|
| `IACCM_cDrvrSelnFaultSts` | uint8 | 2 | REQ-DTC-002, REQ-DTC-003 |
| `IACCM_cDebounceCycles` | uint8 | 5 | REQ-DTC-002 |

## Components

| Component | Kind | Output | Requirements | Description |
|---|---|---|---|---|
| SetCondition | any_equal | `bAnyFaultActv` | REQ-DTC-002 | True if ANY input equals the fault status (conditions A-E). |
| Debounce | consecutive_counter | `bSetDebounced` | REQ-DTC-002 | True once the input has been true for >= threshold consecutive execution cycles. |
| ClearCondition | all_not_equal | `bAllFaultClr` | REQ-DTC-003 | True if ALL inputs differ from the fault status (conditions A-E). |
| DtcStateMachine | valid_invalid_chart | `IACCM_bDtcDrvrSelnInvld` | REQ-DTC-002, REQ-DTC-003 | VALID(0) -> INVALID(1) when debounced set condition; INVALID(1) -> VALID(0) when all clear. |

## Requirement Coverage

| Requirement | Mapped elements |
|---|---|
| REQ-DTC-002 | 43 |
| REQ-DTC-003 | 32 |

## Exit-Criteria Checks

| Check | Result | Detail |
|---|---|---|
| model_opens_and_updates | PASS | Model loaded and updated without errors. |
| no_unresolved_references | PASS | All variables resolve to the data dictionary; no broken links. |
| no_unconnected_ports | PASS | Every block port is connected. |
| manifest_elements_exist | PASS | All manifest SIDs resolve to model objects. |
| requirement_mapping_complete | PASS | Every element maps to an active requirement and every active requirement is realised. |

## Modelling Assumptions (confirm with requirement owner)

- IP_* input signals are uint8; IACCM_bDtcDrvrSelnInvld is boolean (b-prefix).
- Base execution step is 0.01 s (placeholder until the ECU task rate is confirmed).
- The debounce counter counts execution cycles (1 count per step); the debounce_cycle_time note in the component description is not modelled yet.
- No min/max range is declared on IP_* signals until the signal specification is available.

## Warnings

- Assumption: IP_* input signals are uint8; IACCM_bDtcDrvrSelnInvld is boolean (b-prefix).
- Assumption: Base execution step is 0.01 s (placeholder until the ECU task rate is confirmed).
- Assumption: The debounce counter counts execution cycles (1 count per step); the debounce_cycle_time note in the component description is not modelled yet.
- Assumption: No min/max range is declared on IP_* signals until the signal specification is available.

## Overall Status: WARNING
