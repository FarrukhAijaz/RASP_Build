# SIL Equivalence Tolerances

`mil_sil_tolerances.json` holds the approved differences between the Stage 10 MIL simulation log and the Stage 12 SIL simulation log.

- `defaultAbsolute` applies to every signal that is not listed. The model has only integer and boolean signals, so it is 0 (bit-exact).
- A `signals` entry is `{ "name": "<signal>", "absolute": <value>, "reason": "<why>", "approvedBy": "<name>" }`. Entries without a reason or approver are rejected by Stage 12.
