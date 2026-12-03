# Stage 4 Model Change Report

- Run: RUN-2026-0001
- Generated: 2026-10-20T10:17:37
- Model: `model/generated/iacc_dtc_manager_v0.1.0_60f91f56/iacc_dtc_manager.slx`
- Spec version: 0.1.0 (template v0.1.0)
- Requirements source hash: `60f91f5688754766fb914137de10d25f5679b24f4e2c7c6237137cca16f9512b`
- Previous manifest: none (initial model creation)

## Summary

| Change | Count |
|---|---|
| Added | 58 |
| Modified | 0 |
| Removed | 0 |
| Unchanged | 0 |

## Added elements

| Element | Requirements |
|---|---|
| `block\|iacc_dtc_manager/DtcDrvrSelnInvld/ClearCondition/Cmp_IP_stACCDrvrSelnSts` | REQ-DTC-003 |
| `block\|iacc_dtc_manager/DtcDrvrSelnInvld/ClearCondition/Cmp_IP_stCrsCtrlActv` | REQ-DTC-003 |
| `block\|iacc_dtc_manager/DtcDrvrSelnInvld/ClearCondition/Cmp_IP_stIACC1DrvrSelnSts` | REQ-DTC-003 |
| `block\|iacc_dtc_manager/DtcDrvrSelnInvld/ClearCondition/Cmp_IP_stIACC2DrvrSelnSts` | REQ-DTC-003 |
| `block\|iacc_dtc_manager/DtcDrvrSelnInvld/ClearCondition/Cmp_IP_stISADrvrSeln` | REQ-DTC-003 |
| `block\|iacc_dtc_manager/DtcDrvrSelnInvld/ClearCondition/FaultSts` | REQ-DTC-003 |
| `block\|iacc_dtc_manager/DtcDrvrSelnInvld/ClearCondition/IP_stACCDrvrSelnSts` | REQ-DTC-003 |
| `block\|iacc_dtc_manager/DtcDrvrSelnInvld/ClearCondition/IP_stCrsCtrlActv` | REQ-DTC-003 |
| `block\|iacc_dtc_manager/DtcDrvrSelnInvld/ClearCondition/IP_stIACC1DrvrSelnSts` | REQ-DTC-003 |
| `block\|iacc_dtc_manager/DtcDrvrSelnInvld/ClearCondition/IP_stIACC2DrvrSelnSts` | REQ-DTC-003 |
| `block\|iacc_dtc_manager/DtcDrvrSelnInvld/ClearCondition/IP_stISADrvrSeln` | REQ-DTC-003 |
| `block\|iacc_dtc_manager/DtcDrvrSelnInvld/ClearCondition/Logic AND` | REQ-DTC-003 |
| `block\|iacc_dtc_manager/DtcDrvrSelnInvld/ClearCondition/bAllFaultClr` | REQ-DTC-003 |
| `block\|iacc_dtc_manager/DtcDrvrSelnInvld/Debounce/CountReached` | REQ-DTC-002 |
| `block\|iacc_dtc_manager/DtcDrvrSelnInvld/Debounce/IncrementSat` | REQ-DTC-002 |
| `block\|iacc_dtc_manager/DtcDrvrSelnInvld/Debounce/One` | REQ-DTC-002 |
| `block\|iacc_dtc_manager/DtcDrvrSelnInvld/Debounce/PrevCount` | REQ-DTC-002 |
| `block\|iacc_dtc_manager/DtcDrvrSelnInvld/Debounce/ResetOnFalse` | REQ-DTC-002 |
| `block\|iacc_dtc_manager/DtcDrvrSelnInvld/Debounce/Threshold` | REQ-DTC-002 |
| `block\|iacc_dtc_manager/DtcDrvrSelnInvld/Debounce/Zero` | REQ-DTC-002 |
| `block\|iacc_dtc_manager/DtcDrvrSelnInvld/Debounce/bAnyFaultActv` | REQ-DTC-002 |
| `block\|iacc_dtc_manager/DtcDrvrSelnInvld/Debounce/bSetDebounced` | REQ-DTC-002 |
| `block\|iacc_dtc_manager/DtcDrvrSelnInvld/SetCondition/Cmp_IP_stACCDrvrSelnSts` | REQ-DTC-002 |
| `block\|iacc_dtc_manager/DtcDrvrSelnInvld/SetCondition/Cmp_IP_stCrsCtrlActv` | REQ-DTC-002 |
| `block\|iacc_dtc_manager/DtcDrvrSelnInvld/SetCondition/Cmp_IP_stIACC1DrvrSelnSts` | REQ-DTC-002 |
| `block\|iacc_dtc_manager/DtcDrvrSelnInvld/SetCondition/Cmp_IP_stIACC2DrvrSelnSts` | REQ-DTC-002 |
| `block\|iacc_dtc_manager/DtcDrvrSelnInvld/SetCondition/Cmp_IP_stISADrvrSeln` | REQ-DTC-002 |
| `block\|iacc_dtc_manager/DtcDrvrSelnInvld/SetCondition/FaultSts` | REQ-DTC-002 |
| `block\|iacc_dtc_manager/DtcDrvrSelnInvld/SetCondition/IP_stACCDrvrSelnSts` | REQ-DTC-002 |
| `block\|iacc_dtc_manager/DtcDrvrSelnInvld/SetCondition/IP_stCrsCtrlActv` | REQ-DTC-002 |
| `block\|iacc_dtc_manager/DtcDrvrSelnInvld/SetCondition/IP_stIACC1DrvrSelnSts` | REQ-DTC-002 |
| `block\|iacc_dtc_manager/DtcDrvrSelnInvld/SetCondition/IP_stIACC2DrvrSelnSts` | REQ-DTC-002 |
| `block\|iacc_dtc_manager/DtcDrvrSelnInvld/SetCondition/IP_stISADrvrSeln` | REQ-DTC-002 |
| `block\|iacc_dtc_manager/DtcDrvrSelnInvld/SetCondition/Logic OR` | REQ-DTC-002 |
| `block\|iacc_dtc_manager/DtcDrvrSelnInvld/SetCondition/bAnyFaultActv` | REQ-DTC-002 |
| `component\|iacc_dtc_manager/DtcDrvrSelnInvld` | REQ-DTC-002, REQ-DTC-003 |
| `component\|iacc_dtc_manager/DtcDrvrSelnInvld/ClearCondition` | REQ-DTC-003 |
| `component\|iacc_dtc_manager/DtcDrvrSelnInvld/Debounce` | REQ-DTC-002 |
| `component\|iacc_dtc_manager/DtcDrvrSelnInvld/DtcStateMachine` | REQ-DTC-002, REQ-DTC-003 |
| `component\|iacc_dtc_manager/DtcDrvrSelnInvld/SetCondition` | REQ-DTC-002 |
| `interface_input\|iacc_dtc_manager/DtcDrvrSelnInvld/IP_stACCDrvrSelnSts` | REQ-DTC-002, REQ-DTC-003 |
| `interface_input\|iacc_dtc_manager/DtcDrvrSelnInvld/IP_stCrsCtrlActv` | REQ-DTC-002, REQ-DTC-003 |
| `interface_input\|iacc_dtc_manager/DtcDrvrSelnInvld/IP_stIACC1DrvrSelnSts` | REQ-DTC-002, REQ-DTC-003 |
| `interface_input\|iacc_dtc_manager/DtcDrvrSelnInvld/IP_stIACC2DrvrSelnSts` | REQ-DTC-002, REQ-DTC-003 |
| `interface_input\|iacc_dtc_manager/DtcDrvrSelnInvld/IP_stISADrvrSeln` | REQ-DTC-002, REQ-DTC-003 |
| `interface_input\|iacc_dtc_manager/IP_stACCDrvrSelnSts` | REQ-DTC-002, REQ-DTC-003 |
| `interface_input\|iacc_dtc_manager/IP_stCrsCtrlActv` | REQ-DTC-002, REQ-DTC-003 |
| `interface_input\|iacc_dtc_manager/IP_stIACC1DrvrSelnSts` | REQ-DTC-002, REQ-DTC-003 |
| `interface_input\|iacc_dtc_manager/IP_stIACC2DrvrSelnSts` | REQ-DTC-002, REQ-DTC-003 |
| `interface_input\|iacc_dtc_manager/IP_stISADrvrSeln` | REQ-DTC-002, REQ-DTC-003 |
| `interface_output\|iacc_dtc_manager/DtcDrvrSelnInvld/IACCM_bDtcDrvrSelnInvld` | REQ-DTC-002, REQ-DTC-003 |
| `interface_output\|iacc_dtc_manager/IACCM_bDtcDrvrSelnInvld` | REQ-DTC-002, REQ-DTC-003 |
| `parameter\|dictionary:IACCM_cDebounceCycles` | REQ-DTC-002 |
| `parameter\|dictionary:IACCM_cDrvrSelnFaultSts` | REQ-DTC-002, REQ-DTC-003 |
| `state\|iacc_dtc_manager/DtcDrvrSelnInvld/DtcStateMachine\|state:INVALID` | REQ-DTC-002, REQ-DTC-003 |
| `state\|iacc_dtc_manager/DtcDrvrSelnInvld/DtcStateMachine\|state:VALID` | REQ-DTC-002, REQ-DTC-003 |
| `transition\|iacc_dtc_manager/DtcDrvrSelnInvld/DtcStateMachine\|transition:INVALID->VALID` | REQ-DTC-003 |
| `transition\|iacc_dtc_manager/DtcDrvrSelnInvld/DtcStateMachine\|transition:VALID->INVALID` | REQ-DTC-002 |

## Modified elements

None.

## Removed elements

None.

