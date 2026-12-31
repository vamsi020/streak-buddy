#!/usr/bin/env python3
"""Summarize OSV lockfile findings and enforce the agreed CVSS threshold."""

from __future__ import annotations

import argparse
import json
import sys
from pathlib import Path
from typing import Any


EXPECTED_INPUTS = (
    "pubspec.lock",
    "android/app/gradle.lockfile",
    "android/gradle/verification-metadata.xml",
)
VERIFICATION_METADATA_INPUT = "android/gradle/verification-metadata.xml"


class ScanReportError(Exception):
    """The scanner did not produce a complete, usable report."""


def _input_suffix(path: str) -> str | None:
    normalized = path.replace("\\", "/")
    return next((expected for expected in EXPECTED_INPUTS if normalized.endswith(expected)), None)


def _score_for(vulnerability: dict[str, Any], groups: list[dict[str, Any]]) -> float | None:
    identifiers = {vulnerability.get("id"), *vulnerability.get("aliases", [])}
    scores: list[float] = []
    for group in groups:
        group_ids = set(group.get("ids", [])) | set(group.get("aliases", []))
        if not identifiers.intersection(group_ids):
            continue
        try:
            scores.append(float(group["max_severity"]))
        except (KeyError, TypeError, ValueError):
            pass
    return max(scores) if scores else None


def _advisory_severity(vulnerability: dict[str, Any]) -> str:
    return (
        vulnerability.get("database_specific", {}).get("severity")
        or vulnerability.get("ecosystem_specific", {}).get("severity")
        or "UNKNOWN"
    ).upper()


def summarize(report_path: Path, scan_outcome: str, summary_path: Path) -> int:
    try:
        report = json.loads(report_path.read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError) as error:
        raise ScanReportError("OSV report is absent or invalid; dependency scan did not complete.") from error

    results = report.get("results") if isinstance(report, dict) else None
    if not isinstance(results, list):
        raise ScanReportError("OSV report has no results array; dependency scan did not complete.")
    if report.get("errors") or report.get("error"):
        raise ScanReportError("OSV report contains scanner errors; dependency scan did not complete.")
    scanned: dict[str, int] = {}
    findings_by_key: dict[tuple[str, str, str], dict[str, Any]] = {}
    source_priority = {
        "pubspec.lock": 0,
        "android/app/gradle.lockfile": 1,
        VERIFICATION_METADATA_INPUT: 2,
    }
    for result in results:
        if not isinstance(result, dict):
            continue
        if result.get("errors") or result.get("error"):
            raise ScanReportError("OSV report contains per-lockfile scanner errors.")
        source = result.get("source", {}).get("path", "")
        input_path = _input_suffix(source)
        packages = result.get("packages")
        if input_path is None or not isinstance(packages, list):
            continue
        if any(
            not isinstance(package_result, dict)
            or not isinstance(package_result.get("package"), dict)
            or not package_result["package"].get("name")
            or not package_result["package"].get("version")
            for package_result in packages
        ):
            raise ScanReportError(f"OSV package inventory is incomplete for {input_path}.")
        scanned[input_path] = scanned.get(input_path, 0) + len(packages)
        for package_result in packages:
            if not isinstance(package_result, dict):
                continue
            package = package_result.get("package", {})
            for vulnerability in package_result.get("vulnerabilities", []) or []:
                if not isinstance(vulnerability, dict):
                    continue
                score = _score_for(vulnerability, package_result.get("groups", []) or [])
                identifiers = [vulnerability.get("id", "unknown")]
                identifiers.extend(
                    alias for alias in vulnerability.get("aliases", []) if alias not in identifiers
                )
                package_name = package.get("name", "unknown")
                package_version = package.get("version", "unknown")
                finding_key = (package_name, package_version, vulnerability.get("id", "unknown"))
                finding_source = input_path
                finding = {
                    "source": finding_source,
                    "package": package_name,
                    "version": package_version,
                    "ids": identifiers,
                    "score": score,
                    "advisory_severity": _advisory_severity(vulnerability),
                }
                existing = findings_by_key.get(finding_key)
                if existing is None or source_priority[finding_source] < source_priority[existing["source"]]:
                    findings_by_key[finding_key] = finding

    missing = [source for source in EXPECTED_INPUTS if source not in scanned]
    if missing:
        raise ScanReportError(
            "OSV report did not cover required input(s): " + ", ".join(missing)
        )
    empty = [source for source, count in scanned.items() if count == 0]
    if empty:
        raise ScanReportError(
            "OSV report has an empty package inventory for: " + ", ".join(empty)
        )
    findings = list(findings_by_key.values())
    if scan_outcome == "failure" and not findings:
        raise ScanReportError("OSV action failed without a vulnerability report; scan itself failed.")

    findings.sort(key=lambda item: (item["source"], item["package"], item["version"], item["ids"][0]))
    blocking = [
        item
        for item in findings
        if (item["score"] is not None and item["score"] >= 7.0)
        or item["advisory_severity"] in {"HIGH", "CRITICAL"}
    ]
    lines = [
        "## OSV dependency scan",
        "",
        "Scanned package inventory: "
        + ", ".join(f"`{name}` ({count} packages)" for name, count in sorted(scanned.items()))
        + ".",
        "",
    ]
    if not findings:
        lines.append("No vulnerabilities found in the selected lockfiles.")
    else:
        lines.extend(
            [
                f"Findings: {len(findings)}; blocking HIGH/CRITICAL (CVSS ≥ 7.0 or advisory severity): {len(blocking)}.",
                "",
                "| Advisory severity | CVSS max | Input | Package | Advisory IDs |",
                "| --- | ---: | --- | --- | --- |",
            ]
        )
        for finding in findings:
            score = f"{finding['score']:.1f}" if finding["score"] is not None else "unscored"
            advisory_ids = ", ".join(finding["ids"]).replace("|", "\\|")
            lines.append(
                f"| {finding['advisory_severity']} | {score} | `{finding['source']}` | "
                f"`{finding['package']}@{finding['version']}` | {advisory_ids} |"
            )

    summary_path.parent.mkdir(parents=True, exist_ok=True)
    with summary_path.open("a", encoding="utf-8") as summary:
        summary.write("\n".join(lines) + "\n")
    print(f"OSV summary written; {len(findings)} findings, {len(blocking)} HIGH/CRITICAL.")
    return 1 if blocking else 0


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--report", type=Path, required=True)
    parser.add_argument("--scan-outcome", choices=("success", "failure"), required=True)
    parser.add_argument("--summary", type=Path, required=True)
    args = parser.parse_args()
    try:
        return summarize(args.report, args.scan_outcome, args.summary)
    except ScanReportError as error:
        print(f"OSV summary error: {error}", file=sys.stderr)
        return 2


if __name__ == "__main__":
    raise SystemExit(main())
