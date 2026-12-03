# Stage 6 AUTOSAR Mapping Report

- Run: RUN-2026-0001
- Generated: 2026-10-20T11:47:09
- Status: **WARNING**
- Platform: AUTOSAR Classic, schema R22-11
- Source model: `model/generated/iacc_dtc_manager_v0.1.0_60f91f56/iacc_dtc_manager.slx` (unchanged)
- AUTOSAR model: `model/autosar/iacc_dtc_manager_v0.1.0_60f91f56/iacc_dtc_manager.slx`
- Component: `iacc_dtc_manager` (ApplicationSoftwareComponent), base step 0.01 s

## Ports

| Signal | Direction | Port | Interface | Data element | Access |
|---|---|---|---|---|---|
| `IP_stACCDrvrSelnSts` | in | `IP_stACCDrvrSelnSts` | `IP_stACCDrvrSelnSts` | `IP_stACCDrvrSelnSts` | ImplicitReceive |
| `IP_stIACC1DrvrSelnSts` | in | `IP_stIACC1DrvrSelnSts` | `IP_stIACC1DrvrSelnSts` | `IP_stIACC1DrvrSelnSts` | ImplicitReceive |
| `IP_stIACC2DrvrSelnSts` | in | `IP_stIACC2DrvrSelnSts` | `IP_stIACC2DrvrSelnSts` | `IP_stIACC2DrvrSelnSts` | ImplicitReceive |
| `IP_stISADrvrSeln` | in | `IP_stISADrvrSeln` | `IP_stISADrvrSeln` | `IP_stISADrvrSeln` | ImplicitReceive |
| `IP_stCrsCtrlActv` | in | `IP_stCrsCtrlActv` | `IP_stCrsCtrlActv` | `IP_stCrsCtrlActv` | ImplicitReceive |
| `IACCM_bDtcDrvrSelnInvld` | out | `IACCM_bDtcDrvrSelnInvld` | `IACCM_bDtcDrvrSelnInvld` | `IACCM_bDtcDrvrSelnInvld` | ImplicitSend |

## Runnables and Events

| Runnable | Kind |
|---|---|
| `iacc_dtc_manager_Init` | initialize |
| `iacc_dtc_manager_Step` | periodic |

| Timing event | Period (s) | Triggers |
|---|---|---|
| `Event_iacc_dtc_manager_Step` | 0.01 | `/Components/iacc_dtc_manager/iacc_dtc_manager_IB/iacc_dtc_manager_Step` |

## Calibration Parameters

| Parameter | Storage class | Calibration access | Init value |
|---|---|---|---|
| `IACCM_cDrvrSelnFaultSts` | InternalCalPrm | READ-WRITE | 2 |
| `IACCM_cDebounceCycles` | InternalCalPrm | READ-WRITE | 5 |

## ARXML

| File | SHA-256 |
|---|---|
| `autosar/arxml/stage6/iacc_dtc_manager_component.arxml` | `24b4db728ad37a8941aabdc9324e6abffdacad05280db7cf791b580af0cf046f` |
| `autosar/arxml/stage6/iacc_dtc_manager_datatype.arxml` | `5541c1837ca77913aa69a881d59e2be0d7e1eaa1f052e1082b518880bdd13bc9` |
| `autosar/arxml/stage6/iacc_dtc_manager_implementation.arxml` | `50c36a2463dde10f7e5f520f45317bede9b3c0091c705b9d7cc40b117af3b207` |
| `autosar/arxml/stage6/iacc_dtc_manager_interface.arxml` | `93c02c5fe57f85ee98875afe30fce6e6db19f0eb2855eaac7456b1c82a714622` |

## Checks

| Check | Severity | Result | Detail |
|---|---|---|---|
| autosar_target_configured | error | PASS | system target autosar.tlc, schema R22-11 (expected autosar.tlc, R22-11). |
| component_defined | error | PASS | Application software component /Components/iacc_dtc_manager in model and ARXML. |
| ports_and_interfaces_mapped | error | PASS | 5 inports and 1 outports mapped to ports, Sender-Receiver interfaces and data elements. |
| runnables_configured | error | PASS | Initialize and periodic runnables are mapped and present in the ARXML. |
| timing_event_matches_base_step | error | PASS | Timing event Event_iacc_dtc_manager_Step: period 0.01 s, model base step 0.01 s, expected 0.01 s, triggers iacc_dtc_manager_Step. |
| data_types_defined | error | PASS | Implementation data types in ARXML: boolean, uint8. |
| calibration_parameters_mapped | error | PASS | 2 calibration parameters in the ARXML with matching access and initial value. |
| autosar_model_validation | error | PASS | autosar.api.validateModel: no issues reported |
| arxml_generated | error | PASS | 4 ARXML files, all well-formed; schema http://autosar.org/schema/r4.0 AUTOSAR_00051.xsd. |
| stage4_elements_preserved | error | PASS | All 58 Stage 4 manifest elements resolve by SID. |
| requirement_links_preserved | error | PASS | 37 requirement links in the AUTOSAR copy validate against the Stage 4 manifest. |

## Assumptions

- AUTOSAR Classic schema version R22-11 (the Simulink default) is used until the target BSW/RTE release is confirmed.
- Port, interface and data element names equal the signal names; interfaces are Sender-Receiver (no Client-Server or mode interfaces are required by this component).
- Inports use implicit receive and the outport uses implicit send; explicit RTE access is not required by the requirements.
- The component has one initialize runnable and one periodic runnable triggered by a timing event at the 0.01 s base step (placeholder until the ECU task rate is confirmed).
- Dictionary parameters are exposed as internal calibration parameters (AUTOSAR.Parameter, InternalCalPrm, read-write calibration access); no memory sections or SwAddrMethods beyond the AUTOSAR defaults are defined.
