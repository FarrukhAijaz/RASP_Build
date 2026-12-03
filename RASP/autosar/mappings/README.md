# AUTOSAR Mappings

- `autosar_spec.json`: Stage 6 input specification (component, ports and interfaces, runnables, initialization and timing events, data access, calibration parameters, assumptions). Edit it to change the mapping; Stage 6 fails when the model or ARXML does not match it.

## Delivery boundary

The deliverable is generated AUTOSAR component C and ARXML, verified by MIL and SIL. ECU deployment, OS task scheduling, and production RTE/BSW integration are out of scope. The RTE stubs used for compilation/testing are not a production RTE.

The component has separate initialization and periodic runnables, each with one matching C symbol:

| Runnable / C symbol | Trigger |
|---|---|
| `iacc_dtc_manager_Init` | `Event_iacc_dtc_manager_Init` (`InitEvent`) |
| `iacc_dtc_manager_Step` | `Event_iacc_dtc_manager_Step` (`TimingEvent`, 0.01 s) |

The 10 ms period remains an explicit model assumption. Port mappings retain implicit Sender-Receiver access (`Rte_IRead_*` / `Rte_IWrite_*`), not explicit `Rte_Read` / `Rte_Write` APIs.

Stage 6 configures events through the native AUTOSAR API. Stage 6 and Stage 11 validate event names, exact runnable references, and matching C symbols. Stage 11 also compares initialization events, timing events and symbols with the Stage 6 export; generated outputs must not be hand-edited to bypass these checks.

Focused regression tests: `tests/validate_autosar_entrypointsTest.m` (MATLAB `matlab.unittest`). Changes require a new isolated approved run; historical published packages are not rewritten.
