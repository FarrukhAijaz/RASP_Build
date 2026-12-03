# RASP development distribution

This branch (`rasp-development`) is a fresh-history snapshot of the current tracked development project, including the working-tree edits present when the split was prepared. It preserves the models, generated code, historical benchmarks, reports, bundled toolkit, tests and development sources. It is not a minimal reusable agents package.

For the reusable RASP agents, contracts, runtime, pipeline helpers and standalone installation/use instructions, select the separate `rasp-agents` branch. Start with its root README. Do not install the development snapshot merely to obtain agent definitions.

## Acquire this branch

```bash
git lfs install
git clone --branch rasp-development --single-branch <repository-url> RASP-development
cd RASP-development
git lfs pull
```

Replace `<repository-url>` with the repository you publish. Large tracked files use Git LFS: pushing a branch without its LFS objects is not a complete distribution. This split creates local branches only; it does not publish either branch or verify a remote clone.

## What is preserved and excluded

- All tracked files and current tracked edits from the original checkout are included, including development history artifacts stored as files.
- Earlier Git commits are not ancestors of this branch. The new root commit represents a snapshot, not a reconstruction of the development timeline.
- Ignored/untracked workstation configuration, local MCP settings, session transcripts, temporary runs and personal credentials are not included.
- The original checkout and its current index/working-tree edits remain unchanged.

## Verification boundary

The previous local source clone and native graphical benchmark checks passed within their documented scope. Full dedicated MCP Stages 0–13 and live specialist execution have not been verified. The latest dedicated run passed Stage 0; Stage 1 completed after an interactive Git pager was terminated, but recorded pager-warning text instead of a source revision hash. Stage 2 was revoked before execution and the run remains `UNCERTAIN`; later stages did not execute. The tracked Stage 1 paging fix is included in this snapshot, but a corrected full MATLAB run has not been performed.

Read [README.md](README.md), [agents/README.md](agents/README.md) and [tests/README.md](tests/README.md) for development context and validation tiers. Historical results and frozen comparisons are evidence, not certification or ECU deployment approval.

## Before public publication

Review the full development tree for proprietary requirements, models, generated code, company/personal metadata and third-party content. This branch intentionally contains the development material; creating it locally is not permission to redistribute every included file. No new license or ownership claim is added. Confirm applicable licenses and redistribution permissions, especially for the bundled toolkit and project inputs, before pushing publicly. Git author metadata and historical reports may also require review.

Publish only after that review, using an explicit destination remote and branch. Do not force-push over unrelated remote work.
