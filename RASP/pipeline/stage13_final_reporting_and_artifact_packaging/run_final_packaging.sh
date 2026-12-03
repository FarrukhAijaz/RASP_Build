#!/usr/bin/env bash
# Publish a deterministic, checksum-verified local delivery package.
set -euo pipefail
export LC_ALL=C
repo=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/../.." && pwd)
cd "$repo"
run_id=${RASP_RUN_ID:-RUN-2026-0001}
[[ "$run_id" =~ ^[A-Za-z0-9_-]+$ ]] || { echo 'Invalid RASP_RUN_ID' >&2; exit 1; }
publication=${RASP_ARTIFACT_DIR:-$(dirname "$repo")/RASP_delivery_artifacts}
mkdir -p "$publication" artifacts/stage13
publication=$(cd "$publication" && pwd)
[[ "$publication/" != "$repo/"* ]] || { echo 'Publication directory must be outside RASP.' >&2; exit 1; }
work=$(mktemp -d)
trap 'rm -rf -- "$work"' EXIT
status_file=artifacts/stage13/stage13_status.json
jq -n --arg run "$run_id" '{runId:$run,stage:"FINAL_REPORTING_AND_ARTIFACT_PACKAGING",status:"FAILED",errors:["Packaging or publication has not completed."],nextStage:""}' > "$status_file"

echo 'STEP 1: verifying upstream gates and required reports.'
statuses=(artifacts/stage4/stage4_status.json artifacts/stage5/traceability_status.json artifacts/stage6/stage6_status.json artifacts/stage7/stage7_status.json artifacts/stage8/stage8_status.json artifacts/stage9/stage9_status.json artifacts/stage10/stage10_status.json artifacts/stage11/stage11_status.json artifacts/stage12/stage12_status.json)
for f in "${statuses[@]}"; do
    jq -e '(.status == "PASSED" or .status == "WARNING") and ((.errors // []) | length == 0)' "$f" >/dev/null
done
for f in reports/stage0_initial_project_report.md reports/stage1_requirements_ingestion_report.md reports/stage2_requirements_import_report.md reports/stage3_requirements_quality_report.md; do
    grep -q 'Overall Status: PASSED' "$f"
done
required=(reports/stage1_requirements_ingestion_report.md reports/stage2_requirement_change_report.md reports/stage3_requirements_quality_report.md reports/stage5_traceability_matrix.md reports/stage4_model_structure_report.md reports/stage6_autosar_mapping_report.md reports/stage7_model_advisor_report.md reports/stage8_test_input_validation_report.md reports/stage9_test_suite_report.md reports/stage10_mil_report.md reports/stage11_code_generation_report.md reports/stage12_sil_report.md reports/stage12_mil_sil_equivalence_report.md)
for f in "${required[@]}"; do [[ -s "$f" ]] || { echo "Missing report: $f" >&2; exit 1; }; done
jq -e '.metrics.scope == "ALL" and .metrics.passed == .metrics.testsTotal and .metrics.failed == 0 and .metrics.requirementsVerified == .metrics.requirements and .metrics.signalsDifferent == 0 and .metrics.cyclesCompared > 0' artifacts/stage12/stage12_status.json >/dev/null
jq -e '.metrics.scope == "ALL" and .metrics.passed == .metrics.testsTotal and .metrics.failed == 0' artifacts/stage10/stage10_status.json >/dev/null
jq -e '.metrics.untraced == 0 and .metrics.brokenLinks == 0 and .metrics.orphanLinks == 0' artifacts/stage5/traceability_status.json >/dev/null
jq -e '.metrics.failedChecks == 0' artifacts/stage7/stage7_status.json >/dev/null
jq -e '(.problems | length == 0) and all(.signals[]; .status == "EQUIVALENT") and all(.codeComparison[]; .status == "IDENTICAL")' artifacts/stage12/mil_sil_comparison.json >/dev/null

model=$(jq -r '.modelFile' artifacts/stage11/stage11_status.json)
model_hash=$(sha256sum "$model" | cut -d ' ' -f1)
for f in artifacts/stage11/stage11_status.json artifacts/stage10/mil_test_results.json artifacts/stage12/sil_test_results.json; do
    [[ $(jq -r '.modelFileSha256' "$f") == "$model_hash" ]] || { echo "Stale model evidence: $f" >&2; exit 1; }
done
code_package=$(jq -r '.codePackage' artifacts/stage11/stage11_status.json)
while IFS=$'\t' read -r rel expected; do
    [[ "$rel" != /* && "$rel" != *'..'* ]] || { echo 'Unsafe manifest path.' >&2; exit 1; }
    [[ $(sha256sum "$code_package/$rel" | cut -d ' ' -f1) == "$expected" ]] || { echo "Code checksum mismatch: $rel" >&2; exit 1; }
done < <(jq -r '.[] | .files[] | [.path,.sha256] | @tsv' "$code_package/code_generation_manifest.json" | sort -u)
source_hash=$(sha256sum requirements/requirements.txt | cut -d ' ' -f1)
[[ $(jq -r '.sourceHash' requirements/requirements_manifest.json) == "$source_hash" ]]

echo 'STEP 2: producing consolidated warning, correction and execution reports.'
{
    printf '# Warning and Exception Report\n\n'
    printf 'Warnings are retained; host SIL validation is not ECU qualification. No test failure waiver is applied.\n\n'
    for f in "${statuses[@]}"; do
        printf '## %s\n\n' "$f"
        printf '### Actionable Warnings\n\n'
        jq -r '(.warnings // []) | if length == 0 then "None.\n" else .[] | "- " + . end' "$f"
        printf '\n### Operating Information\n\n'
        jq -r '(.information // []) | if length == 0 then "None.\n" else .[] | "- " + . end' "$f"
        printf '\n### Delivery Limitations\n\n'
        jq -r '(.limitations // []) | if length == 0 then "None.\n" else .[] | "- " + . end' "$f"
        printf '\n'
    done
    printf '## Early-stage evidence\n\nStages 0–3 use report-based gates. See the included initial project, ingestion, import and quality reports for defaulted fields and exit criteria.\n'
} > reports/stage13_warning_exception_report.md
{
    printf '# Auto-correction Report\n\n'
    jq -r '"Approved automatic fixes applied: " + (.approvedFixesApplied|tostring) + "\n", (.entries[]? | tojson)' artifacts/stage7/auto_correction_log.json
    printf '\nNo additional automatic corrections were performed during packaging. Stage 12 host-only configuration overrides are documented in its SIL report.\n'
} > reports/stage13_auto_correction_report.md
revision=$(git rev-parse HEAD)
requirements_revision=$(git log -1 --format=%H -- requirements)
model_revision=$(git log -1 --format=%H -- "$model")
# Exclude Stage 13's own generated outputs so repeated publication has stable provenance.
git status --porcelain --untracked-files=all | grep -v -E '^.. (artifacts/stage13/|reports/stage13_)' > "$work/source_changes.txt" || true
jq -Rs 'split("\n") | map(select(length > 0))' "$work/source_changes.txt" > "$work/source_changes.json"
upstream_warning=$(jq -s 'any(.[]; .status == "WARNING" or ((.warnings // []) | length > 0))' "${statuses[@]}")
packaging_status=$(jq -r --argjson upstream "$upstream_warning" 'if $upstream or (length > 0) then "WARNING" else "PASSED" end' "$work/source_changes.json")
{
    printf '# Pipeline Execution Summary\n\n- Source HEAD: `%s`\n- Requirements revision: `%s`\n- Model revision: `%s`\n- MATLAB: R2024b\n\n' "$revision" "$requirements_revision" "$model_revision"
    printf '| Stage | Status |\n|---|---|\n'
    printf '| 0–3 | PASSED (report-based gates) |\n'
    for f in "${statuses[@]}"; do jq -r '"| " + .stage + " | " + .status + " |"' "$f"; done
    printf '\n## Verified results\n\n'
    jq -r '"- SIL: " + (.metrics.passed|tostring) + "/" + (.metrics.testsTotal|tostring) + " passed; " + (.metrics.cyclesCompared|tostring) + " MIL/SIL cycles; " + (.metrics.signalsDifferent|tostring) + " differing signals."' artifacts/stage12/stage12_status.json
    printf '\n## Source snapshot\n\nThe package includes working-tree bytes, not Git LFS pointer files. Uncommitted changes are recorded in the manifest; Git revisions identify the baseline, not the complete snapshot.\n\n'
    cat "$work/source_changes.txt"
    printf '\n## Publication\n\nPublished locally outside RASP. The archive is reproducible for unchanged inputs and packaging code. Every included file is SHA-256 verified after extraction. The manifest excludes itself; its checksum is recorded separately to avoid a circular checksum. No remote publication or ECU qualification is claimed.\n'
} > reports/stage13_pipeline_execution_summary.md
required+=(reports/stage13_warning_exception_report.md reports/stage13_auto_correction_report.md reports/stage13_pipeline_execution_summary.md)

echo 'STEP 3: collecting first-party delivery evidence and recording checksums.'
# Git's exclusions omit caches and sample.xlsx; restrict to first-party deliverables.
git ls-files --cached --others --exclude-standard -- requirements model autosar generated_code tests checks pipeline reports logs artifacts agents .github/agents orchestration ci RASP.prj Script.md .gitattributes .gitignore requirements.txt > "$work/files.txt"
grep -v -E '^(artifacts/stage13/|sample\.xlsx$)' "$work/files.txt" | sort -u > "$work/inventory.txt"
for f in "${required[@]}" "$model" "$code_package/source/iacc_dtc_manager.c" tests/test_results/mil_results.mldatx tests/test_results/sil_results.mldatx; do
    grep -Fxq "$f" "$work/inventory.txt" || { echo "Delivery inventory omitted required artifact: $f" >&2; exit 1; }
done
mkdir "$work/package"
while IFS= read -r f; do
    [[ -f "$f" && ! -L "$f" ]] || { echo "Missing or symbolic-link artifact: $f" >&2; exit 1; }
    mkdir -p "$work/package/$(dirname "$f")"
    cp -- "$f" "$work/package/$f"
done < "$work/inventory.txt"
(
    cd "$work/package"
    while IFS= read -r f; do sha256sum "$f"; done < "$work/inventory.txt"
) > "$work/checksums.txt"
while IFS= read -r line; do
    hash=${line:0:64}
    file=${line:66}
    jq -cn --arg path "$file" --arg sha "$hash" --argjson bytes "$(stat -c %s "$work/package/$file")" '{path:$path,sha256:$sha,bytes:$bytes}'
done < "$work/checksums.txt" | jq -s '.' > "$work/inventory.json"
jq -n --arg revision "$revision" --arg requirementsRevision "$requirements_revision" --arg modelRevision "$model_revision" --arg sourceHash "$source_hash" --arg modelHash "$model_hash" --arg run "$run_id" --arg status "$packaging_status" --slurpfile changes "$work/source_changes.json" --slurpfile files "$work/inventory.json" --slurpfile trace artifacts/stage5/traceability_status.json --slurpfile mil artifacts/stage10/stage10_status.json --slurpfile sil artifacts/stage12/stage12_status.json --slurpfile advisor artifacts/stage7/stage7_status.json --slurpfile req requirements/requirements_manifest.json '{schemaVersion:"1.0.0",runId:$run,pipelineStatus:$status,requirementsRevision:$requirementsRevision,modelRevision:$modelRevision,sourceRevision:$revision,sourceChanges:$changes[0],requirementsSourceSha256:$sourceHash,modelSha256:$modelHash,matlabRelease:"R2024b",totalRequirements:$req[0].requirementCount,tracedRequirements:$trace[0].metrics.traced,totalMilTests:$mil[0].metrics.testsTotal,milPassed:$mil[0].metrics.passed,totalSilTests:$sil[0].metrics.testsTotal,silPassed:$sil[0].metrics.passed,modelAdvisorErrors:$advisor[0].metrics.failedChecks,modelAdvisorWarnings:$advisor[0].metrics.warningChecks,modelAdvisorRecordedWarnings:($advisor[0].warnings|length),checksumAlgorithm:"SHA-256",manifestChecksumPolicy:"Manifest excluded from artifacts; checksum provided separately.",publicationType:"local_artifact_directory",artifacts:$files[0]}' > "$work/package/delivery_manifest.json"
cp "$work/package/delivery_manifest.json" artifacts/stage13/delivery_manifest.json
manifest_hash=$(sha256sum "$work/package/delivery_manifest.json" | cut -d ' ' -f1)
package_name="rasp_${run_id}_${manifest_hash:0:12}.tar.gz"
(
    cd "$work/package"
    tar --sort=name --mtime='UTC 1970-01-01' --owner=0 --group=0 --numeric-owner -cf - . | gzip -n > "$work/$package_name"
)

echo 'STEP 4: verifying extracted archive before publication.'
mkdir "$work/extracted"
tar -xzf "$work/$package_name" -C "$work/extracted"
(
    cd "$work/extracted"
    sha256sum --check --status "$work/checksums.txt"
    [[ $(sha256sum delivery_manifest.json | cut -d ' ' -f1) == "$manifest_hash" ]]
)
[[ $(find "$work/extracted" -type f | wc -l) -eq $(($(wc -l < "$work/inventory.txt") + 1)) ]]
archive_hash=$(sha256sum "$work/$package_name" | cut -d ' ' -f1)
if [[ -e "$publication/$package_name" ]]; then
    [[ $(sha256sum "$publication/$package_name" | cut -d ' ' -f1) == "$archive_hash" ]] || { echo 'Reproducibility failure: existing package differs.' >&2; exit 1; }
else
    cp -- "$work/$package_name" "$publication/$package_name"
fi
[[ $(sha256sum "$publication/$package_name" | cut -d ' ' -f1) == "$archive_hash" ]]
printf '%s  %s\n' "$archive_hash" "$package_name" > "$publication/$package_name.sha256"
jq -n --arg run "$run_id" --arg package "$publication/$package_name" --arg sha "$archive_hash" --arg manifest "$manifest_hash" --argjson count "$(wc -l < "$work/inventory.txt")" --argjson upstream "$upstream_warning" --slurpfile changes "$work/source_changes.json" '
    ([if $upstream then "Upstream stages retain unresolved warnings; see the warning and exception report." else empty end,
      if ($changes[0] | length) > 0 then "Working-tree changes are recorded explicitly in the delivery manifest." else empty end]) as $warnings |
    {runId:$run,stage:"FINAL_REPORTING_AND_ARTIFACT_PACKAGING",status:(if ($warnings | length) > 0 then "WARNING" else "PASSED" end),errors:[],warnings:$warnings,
     information:["Every delivery-manifest entry was verified after archive extraction.","Publication is local; no source promotion or warning acceptance is performed."],
     limitations:["Host SIL with stub RTE/BSW is not production ECU qualification."],
     package:$package,packageSha256:$sha,manifestSha256:$manifest,metrics:{artifacts:$count,checksumsVerified:true,published:true},artifacts:["artifacts/stage13/delivery_manifest.json","reports/stage13_warning_exception_report.md","reports/stage13_auto_correction_report.md","reports/stage13_pipeline_execution_summary.md"],nextStage:""}' > "$status_file"
echo "Stage 13 $(jq -r '.status' "$status_file"): verified and published $publication/$package_name"
