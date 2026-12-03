# RASP Stage 1 — Requirements Ingestion Report

- Generated: 2026-10-15 15:47:24
- Source file: requirements/requirements.txt
- Source SHA-256: 60f91f5688754766fb914137de10d25f5679b24f4e2c7c6237137cca16f9512b
- Source git revision: 47afecf2a2dba51302a014d776c1ecafd8ac8087
- Parser version: 1.0.0
- Blocks parsed: 3 (requirements: 2, excluded component descriptions: 1)

## Requirements

| ID | Title | Type |
|---|---|---|
| REQ-DTC-002 | Set IACCM_bDtcDrvrSelnInvld from VALID to INVALID | diagnostic |
| REQ-DTC-003 | Clear IACCM_bDtcDrvrSelnInvld from VALID to INVALID | diagnostic |

## Defaulted Fields (not present in source)

- Priority (defaulted to 'Medium' for all rows; not provided by the source text)
- SafetyLevel (left blank; not provided by the source text — Script.md marks it 'if applicable')

## Component Descriptions (excluded from requirement set)

No shall/should/must statement found, so these are kept as context, not requirements (Stage 3 gate decision on REQ-DTC-001, 2026-10-15).

| ID | Title | Source |
|---|---|---|
| DESC-DTC-001 | iACC DTC | requirements/requirements.txt:L1-L8 |

## Exit Criteria

| Criterion | Status |
|---|---|
| All active requirements have stable unique IDs | PASS |
| No mandatory fields are missing | PASS |
| Normalized file passes schema validation | PASS |

## Overall Status: PASSED
