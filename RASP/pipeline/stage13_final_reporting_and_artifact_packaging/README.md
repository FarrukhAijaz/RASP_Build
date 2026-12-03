# Stage 13 — Final Reporting and Artifact Packaging

Development-only native entrypoint, from the repository root of an owned reviewed development copy with existing Bash, Git, jq, GNU tar, gzip and SHA-256 tools. Direct execution bypasses supervisor isolation/checkpoints; use the [operator workflow](../../agents/README.md) for approved agent-driven packaging. A checksummed engineering-output archive is not proof of a complete clean-clone source distribution; current local runtime/orchestration additions remain untracked unless separately delivered.

```sh
bash pipeline/stage13_final_reporting_and_artifact_packaging/run_final_packaging.sh
```

`RASP_RUN_ID` defaults to `RUN-2026-0001`. `RASP_ARTIFACT_DIR` defaults to the sibling directory `RASP_delivery_artifacts` and must resolve outside the repository. No network upload is performed.

The runner gates the existing stage statuses and early report-based results, requires all specified reports, validates model/code/source hashes, and generates consolidated warning/exception, auto-correction and execution-summary reports. It packages first-party deliverables from Git's tracked/untracked nonignored inventory. Third-party toolkit trees, ignored caches and `sample.xlsx` are excluded; Git LFS files use their actual working-tree contents.

The final manifest includes revisions, explicitly recorded working-tree changes, test/traceability metrics, and every payload file's SHA-256 and size. The manifest excludes itself to avoid circular hashes; its checksum is in Stage 13 status. The archive uses deterministic ordering, timestamps, ownership and gzip metadata. It is extracted and every checksum verified before local publication. Existing archives with the same manifest identity must be byte-identical. Repeat an unchanged run to verify reproducibility.

Successful publication records WARNING when upstream stages retain warnings or the recorded source snapshot contains working-tree changes; otherwise it records PASSED. The delivery manifest records the same decision. Operating information and host-only RTE/BSW delivery limitations are reported separately and do not force WARNING. The dirty-source listing includes packaging source edits and excludes only Stage 13 generated outputs.

FAILED is persisted before processing, and a command failure returns a nonzero exit code. PASSED does not claim remote publication or production ECU qualification. Changes to pipeline code or upstream evidence produce a new content-addressed archive rather than overwriting earlier releases.

Focused packaging-policy verification uses disposable fake native gates, not the live source evidence:

```sh
node --test agents/runtime/final-packaging.test.mjs
```
