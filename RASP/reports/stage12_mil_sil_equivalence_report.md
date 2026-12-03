# Stage 12 MIL/SIL Equivalence Report

- Run: RUN-2026-0001
- Generated: 2026-10-20T19:58:32
- Status: **WARNING**
- MIL reference: `artifacts/stage10/simulation_log.csv` (81 cycles)
- SIL log: `artifacts/stage12/sil_simulation_log.csv` (81 cycles)
- Approved tolerance: 0 absolute by default (`checks/sil/mil_sil_tolerances.json`), 0 signal override(s)

## Signal Comparison

| Signal | Kind | Cycles | Cycles differing | Max difference | Tolerance | Result |
|---|---|---|---|---|---|---|
| `time` | time | 81 | 0 | 1.11022e-16 | 1e-09 | **EQUIVALENT** |
| `testLine` | testLine | 81 | 0 | 0 | 0 | **EQUIVALENT** |
| `IP_stACCDrvrSelnSts` | signal | 81 | 0 | 0 | 0 | **EQUIVALENT** |
| `IP_stIACC1DrvrSelnSts` | signal | 81 | 0 | 0 | 0 | **EQUIVALENT** |
| `IP_stIACC2DrvrSelnSts` | signal | 81 | 0 | 0 | 0 | **EQUIVALENT** |
| `IP_stISADrvrSeln` | signal | 81 | 0 | 0 | 0 | **EQUIVALENT** |
| `IP_stCrsCtrlActv` | signal | 81 | 0 | 0 | 0 | **EQUIVALENT** |
| `IACCM_bDtcDrvrSelnInvld` | signal | 81 | 0 | 0 | 0 | **EQUIVALENT** |

## Code Under Test Versus Stage 11 Package

| File | Result | Detail |
|---|---|---|
| `source/iacc_dtc_manager.c` | **IDENTICAL** | Equal after comment/whitespace normalization (ARXML export UUIDs excluded). |
| `include/iacc_dtc_manager.h` | **IDENTICAL** | Equal after comment/whitespace normalization (ARXML export UUIDs excluded). |
| `include/iacc_dtc_manager_private.h` | **IDENTICAL** | Equal after comment/whitespace normalization (ARXML export UUIDs excluded). |
| `include/iacc_dtc_manager_types.h` | **IDENTICAL** | Equal after comment/whitespace normalization (ARXML export UUIDs excluded). |
| `arxml/iacc_dtc_manager_component.arxml` | **IDENTICAL** | Equal after comment/whitespace normalization (ARXML export UUIDs excluded). |
| `arxml/iacc_dtc_manager_datatype.arxml` | **IDENTICAL** | Equal after comment/whitespace normalization (ARXML export UUIDs excluded). |
| `arxml/iacc_dtc_manager_implementation.arxml` | **IDENTICAL** | Equal after comment/whitespace normalization (ARXML export UUIDs excluded). |
| `arxml/iacc_dtc_manager_interface.arxml` | **IDENTICAL** | Equal after comment/whitespace normalization (ARXML export UUIDs excluded). |

## Differences

None. MIL and SIL agree in every cycle and the tested code equals the Stage 11 code.
