#!/usr/bin/env python3
"""Contract tests for the OSV finding summarizer and fail threshold."""

from __future__ import annotations

import json
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path


ROOT = Path(__file__).resolve().parents[2]
SUMMARIZER = ROOT / "scripts/ci/summarize-osv-report.py"


def result(path: str, package: str, version: str, vulns: list[dict]) -> dict:
    return {
        "source": {"path": f"/workspace/{path}", "type": "lockfile"},
        "packages": [
            {
                "package": {"name": package, "version": version},
                "groups": [],
                "vulnerabilities": vulns,
            }
        ],
    }


def vulnerability(identifier: str, score: str | None, severity: str) -> dict:
    group = {"ids": [identifier], "aliases": [], "max_severity": score} if score else None
    return {
        "id": identifier,
        "aliases": [],
        "database_specific": {"severity": severity},
        "severity": [],
        "_test_group": group,
    }


class OsvSummarizerTest(unittest.TestCase):
    def invoke(self, report: dict | None, outcome: str = "success") -> tuple[subprocess.CompletedProcess, str]:
        with tempfile.TemporaryDirectory() as temp_dir:
            temp = Path(temp_dir)
            report_path = temp / "report.json"
            summary_path = temp / "summary.md"
            if report is not None:
                for item in report.get("results", []):
                    for pkg in item.get("packages", []):
                        groups = []
                        for vuln in pkg["vulnerabilities"]:
                            group = vuln.pop("_test_group", None)
                            if group:
                                groups.append(group)
                        pkg["groups"] = groups
                report_path.write_text(json.dumps(report), encoding="utf-8")
            completed = subprocess.run(
                [
                    sys.executable,
                    str(SUMMARIZER),
                    "--report",
                    str(report_path),
                    "--scan-outcome",
                    outcome,
                    "--summary",
                    str(summary_path),
                ],
                capture_output=True,
                text=True,
                check=False,
            )
            return completed, summary_path.read_text(encoding="utf-8") if summary_path.exists() else ""

    @staticmethod
    def clean_report(vulns: list[dict]) -> dict:
        return {"results": [result("pubspec.lock", "pub:sample", "1.0.0", vulns)]}

    def test_only_cvss_seven_or_higher_blocks(self) -> None:
        report = self.clean_report(
            [
                vulnerability("GHSA-high", "7.0", "HIGH"),
                vulnerability("GHSA-moderate", "6.9", "MODERATE"),
                vulnerability("GHSA-unscored", None, "UNKNOWN"),
            ]
        )
        completed, summary = self.invoke(report)
        self.assertEqual(completed.returncode, 1)
        self.assertIn("blocking HIGH/CRITICAL", summary)
        self.assertIn(": 1.", summary)
        self.assertIn("GHSA-high", summary)
        self.assertIn("GHSA-unscored", summary)

    def test_lower_and_unknown_findings_are_reported_but_do_not_block(self) -> None:
        report = self.clean_report(
            [
                vulnerability("GHSA-low", "6.9", "MODERATE"),
                vulnerability("GHSA-unknown", None, "UNKNOWN"),
            ]
        )
        completed, summary = self.invoke(report, outcome="failure")
        self.assertEqual(completed.returncode, 0)
        self.assertIn("GHSA-low", summary)
        self.assertIn("GHSA-unknown", summary)
        self.assertIn("| MODERATE | 6.9 |", summary)
        self.assertIn("| UNKNOWN | unscored |", summary)

    def test_authoritative_severity_blocks_when_cvss_score_is_below_threshold(self) -> None:
        report = self.clean_report(
            [
                vulnerability("GHSA-conflicting-high", "6.5", "HIGH"),
                vulnerability("GHSA-conflicting-critical", "6.5", "CRITICAL"),
            ]
        )
        completed, summary = self.invoke(report)
        self.assertEqual(completed.returncode, 1)
        self.assertIn("| HIGH | 6.5 |", summary)
        self.assertIn("| CRITICAL | 6.5 |", summary)

    def test_unscored_high_and_critical_block(self) -> None:
        for severity in ("HIGH", "CRITICAL"):
            completed, _ = self.invoke(self.clean_report([vulnerability(f"GHSA-{severity}", None, severity)]))
            self.assertEqual(completed.returncode, 1)

    def test_scanner_error_fails_closed(self) -> None:
        report = self.clean_report([vulnerability("GHSA-low", "6.9", "MODERATE")])
        report["errors"] = [{"message": "simulated timeout"}]
        completed, _ = self.invoke(report, outcome="failure")
        self.assertEqual(completed.returncode, 2)

    def test_empty_inventory_fails_closed(self) -> None:
        report = {"results": [{"source": {"path": "/workspace/pubspec.lock"}, "packages": []}]}
        completed, _ = self.invoke(report)
        self.assertEqual(completed.returncode, 2)

    def test_missing_report_and_missing_input_fail_closed(self) -> None:
        completed, _ = self.invoke(None)
        self.assertEqual(completed.returncode, 2)
        completed, _ = self.invoke({"results": []})
        self.assertEqual(completed.returncode, 2)


if __name__ == "__main__":
    unittest.main()
