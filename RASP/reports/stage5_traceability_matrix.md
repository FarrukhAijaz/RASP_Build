# Stage 5 Requirements-to-Model Traceability Matrix

- Run: RUN-2026-0001
- Generated: 2026-10-20T15:49:53
- Model: `model/generated/iacc_dtc_manager_v0.1.0_60f91f56/iacc_dtc_manager.slx`
- Links created this run: 0, refreshed: 0, total links: 37

## Requirement Summary

| Requirement | Linked elements | Planned tests | Test result |
|---|---|---|---|
| REQ-DTC-002 | 19 | TC-REQ-DTC-002-01, TC-REQ-DTC-002-02, TC-REQ-DTC-002-03, TC-REQ-DTC-002-04, TC-REQ-DTC-002-05, TC-REQ-DTC-002-06, TC-REQ-DTC-002-07, TC-REQ-DTC-002-08, TC-REQ-DTC-002-09, TC-REQ-DTC-002-10, TC-REQ-DTC-002-11, TC-REQ-DTC-002-12, TC-REQ-DTC-002-13, TC-REQ-DTC-002-14, TC-REQ-DTC-002-15, TC-REQ-DTC-002-16 | pending (Stage 10) |
| REQ-DTC-003 | 18 | TC-REQ-DTC-003-01, TC-REQ-DTC-003-02, TC-REQ-DTC-003-03, TC-REQ-DTC-003-04, TC-REQ-DTC-003-05, TC-REQ-DTC-003-06, TC-REQ-DTC-003-07, TC-REQ-DTC-003-08, TC-REQ-DTC-003-09, TC-REQ-DTC-003-10, TC-REQ-DTC-003-11 | pending (Stage 10) |

## Requirement to Model Element Matrix

| Requirement | Link type | Model element | Resolved |
|---|---|---|---|
| REQ-DTC-002 | Implement | `iacc_dtc_manager/DtcDrvrSelnInvld` | yes |
| REQ-DTC-003 | Implement | `iacc_dtc_manager/DtcDrvrSelnInvld` | yes |
| REQ-DTC-002 | Implement | `iacc_dtc_manager/IP_stACCDrvrSelnSts` | yes |
| REQ-DTC-003 | Implement | `iacc_dtc_manager/IP_stACCDrvrSelnSts` | yes |
| REQ-DTC-002 | Implement | `iacc_dtc_manager/DtcDrvrSelnInvld/IP_stACCDrvrSelnSts` | yes |
| REQ-DTC-003 | Implement | `iacc_dtc_manager/DtcDrvrSelnInvld/IP_stACCDrvrSelnSts` | yes |
| REQ-DTC-002 | Implement | `iacc_dtc_manager/IP_stIACC1DrvrSelnSts` | yes |
| REQ-DTC-003 | Implement | `iacc_dtc_manager/IP_stIACC1DrvrSelnSts` | yes |
| REQ-DTC-002 | Implement | `iacc_dtc_manager/DtcDrvrSelnInvld/IP_stIACC1DrvrSelnSts` | yes |
| REQ-DTC-003 | Implement | `iacc_dtc_manager/DtcDrvrSelnInvld/IP_stIACC1DrvrSelnSts` | yes |
| REQ-DTC-002 | Implement | `iacc_dtc_manager/IP_stIACC2DrvrSelnSts` | yes |
| REQ-DTC-003 | Implement | `iacc_dtc_manager/IP_stIACC2DrvrSelnSts` | yes |
| REQ-DTC-002 | Implement | `iacc_dtc_manager/DtcDrvrSelnInvld/IP_stIACC2DrvrSelnSts` | yes |
| REQ-DTC-003 | Implement | `iacc_dtc_manager/DtcDrvrSelnInvld/IP_stIACC2DrvrSelnSts` | yes |
| REQ-DTC-002 | Implement | `iacc_dtc_manager/IP_stISADrvrSeln` | yes |
| REQ-DTC-003 | Implement | `iacc_dtc_manager/IP_stISADrvrSeln` | yes |
| REQ-DTC-002 | Implement | `iacc_dtc_manager/DtcDrvrSelnInvld/IP_stISADrvrSeln` | yes |
| REQ-DTC-003 | Implement | `iacc_dtc_manager/DtcDrvrSelnInvld/IP_stISADrvrSeln` | yes |
| REQ-DTC-002 | Implement | `iacc_dtc_manager/IP_stCrsCtrlActv` | yes |
| REQ-DTC-003 | Implement | `iacc_dtc_manager/IP_stCrsCtrlActv` | yes |
| REQ-DTC-002 | Implement | `iacc_dtc_manager/DtcDrvrSelnInvld/IP_stCrsCtrlActv` | yes |
| REQ-DTC-003 | Implement | `iacc_dtc_manager/DtcDrvrSelnInvld/IP_stCrsCtrlActv` | yes |
| REQ-DTC-002 | Implement | `iacc_dtc_manager/DtcDrvrSelnInvld/SetCondition` | yes |
| REQ-DTC-002 | Implement | `iacc_dtc_manager/DtcDrvrSelnInvld/Debounce` | yes |
| REQ-DTC-003 | Implement | `iacc_dtc_manager/DtcDrvrSelnInvld/ClearCondition` | yes |
| REQ-DTC-002 | Implement | `iacc_dtc_manager/DtcDrvrSelnInvld/DtcStateMachine` | yes |
| REQ-DTC-003 | Implement | `iacc_dtc_manager/DtcDrvrSelnInvld/DtcStateMachine` | yes |
| REQ-DTC-002 | Implement | `iacc_dtc_manager/DtcDrvrSelnInvld/DtcStateMachine/VALID` | yes |
| REQ-DTC-003 | Implement | `iacc_dtc_manager/DtcDrvrSelnInvld/DtcStateMachine/VALID` | yes |
| REQ-DTC-002 | Implement | `iacc_dtc_manager/DtcDrvrSelnInvld/DtcStateMachine/INVALID` | yes |
| REQ-DTC-003 | Implement | `iacc_dtc_manager/DtcDrvrSelnInvld/DtcStateMachine/INVALID` | yes |
| REQ-DTC-002 | Implement | `iacc_dtc_manager/DtcDrvrSelnInvld/DtcStateMachine/transition(#31)` | yes |
| REQ-DTC-003 | Implement | `iacc_dtc_manager/DtcDrvrSelnInvld/DtcStateMachine/transition(#29)` | yes |
| REQ-DTC-002 | Implement | `iacc_dtc_manager/DtcDrvrSelnInvld/IACCM_bDtcDrvrSelnInvld` | yes |
| REQ-DTC-003 | Implement | `iacc_dtc_manager/DtcDrvrSelnInvld/IACCM_bDtcDrvrSelnInvld` | yes |
| REQ-DTC-002 | Implement | `iacc_dtc_manager/IACCM_bDtcDrvrSelnInvld` | yes |
| REQ-DTC-003 | Implement | `iacc_dtc_manager/IACCM_bDtcDrvrSelnInvld` | yes |

## Checks

| Check | Severity | Result | Detail |
|---|---|---|---|
| model_matches_current_requirements | error | PASS | Stage 4 manifest was generated from the current requirements source hash. |
| active_requirements_in_set | error | PASS | Every active requirement exists in the requirement set with current content. |
| requirements_linked_to_model | error | PASS | Every active requirement links to at least one model element. |
| required_elements_linked | error | PASS | Every link-required model element carries a link for each mapped requirement. |
| no_broken_links | error | PASS | All links resolve to an existing model element and requirement. |
| no_orphan_links | error | PASS | Every link matches a Stage 4 manifest mapping. |
| no_stale_links | error | PASS | Every link was made against the current requirement text. |
| changed_requirements_relinked | error | PASS | All changed requirements (0) carry current links. |
| testable_requirements_have_planned_test | error | PASS | Every active requirement has at least one planned test. |

## Overall Status: PASSED
