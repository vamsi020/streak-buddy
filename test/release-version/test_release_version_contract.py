#!/usr/bin/env python3
"""Static and fixture checks for the reviewed Release Please contract.

These tests never call GitHub or create a release. Release Please owns the
remote PR/tag state machine; the fixture checks protect its configured inputs,
version rules, and event/credential boundaries locally.
"""

from __future__ import annotations

import json
import re
import unittest
from pathlib import Path


ROOT = Path(__file__).resolve().parents[2]
CONFIG_PATH = ROOT / ".release-please-config.json"
MANIFEST_PATH = ROOT / ".release-please-manifest.json"
FIXTURE_PATH = Path(__file__).with_name("commits.json")
RELEASE_PLEASE_ACTION = (
    "googleapis/release-please-action@"
    "27f1e904f8f8f51ba798e71484ab92895a74d0dc"
)


def assert_push_main_only(test: unittest.TestCase, text: str) -> None:
    trigger = re.search(r"(?ms)^on:\n(.*?)(?=^\S|\Z)", text)
    test.assertIsNotNone(trigger, "workflow trigger missing")
    test.assertEqual(trigger.group(1).strip(), "push:\n    branches:\n      - main")


def bump_for_conventional_commit(message: str) -> str | None:
    """Model Release Please's documented default Conventional Commit mapping."""
    first_line, _, body = message.partition("\n")
    match = re.match(
        r"^(?P<type>[A-Za-z0-9][A-Za-z0-9_-]*)(?:\([^\n)]*\))?(?P<bang>!)?:\s+.+$",
        first_line,
    )
    if not match:
        return None

    commit_type = match.group("type").lower()
    breaking = bool(match.group("bang")) or bool(
        re.search(r"(?im)^BREAKING(?: CHANGE|-CHANGE):\s*\S", body)
    )
    if breaking:
        return "major"
    if commit_type in {"feat", "feature"}:
        return "minor"
    # Release Please's default visible changelog sections include fixes,
    # performance improvements and reverts; other types are hidden and do not
    # trigger a release unless they carry a breaking-change note.
    if commit_type in {"fix", "perf", "revert"}:
        return "patch"
    return None


def next_version(current: str, bumps: list[str | None]) -> str | None:
    rank = {None: 0, "patch": 1, "minor": 2, "major": 3}
    bump = max(bumps, key=lambda item: rank[item], default=None)
    if bump is None:
        return None
    major, minor, patch = (int(part) for part in current.split("."))
    if bump == "major":
        return f"{major + 1}.0.0"
    if bump == "minor":
        return f"{major}.{minor + 1}.0"
    return f"{major}.{minor}.{patch + 1}"


def release_pr_candidate(current: str, messages: list[str]) -> dict | None:
    """Build a deterministic local fixture result for no-op/idempotence checks."""
    bumps = [bump_for_conventional_commit(message) for message in messages]
    version = next_version(current, bumps)
    if version is None:
        return None
    return {
        "title": f"chore: release v{version}",
        "tag": f"v{version}",
        "version": version,
        "release_notes": [
            message.splitlines()[0]
            for message, bump in zip(messages, bumps)
            if bump is not None
        ],
    }


class ReleaseVersionContractTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls) -> None:
        cls.config = json.loads(CONFIG_PATH.read_text())
        cls.manifest = json.loads(MANIFEST_PATH.read_text())
        cls.fixture = json.loads(FIXTURE_PATH.read_text())
        cls.release_workflow_text = (
            ROOT / ".github/workflows/release-version.yml"
        ).read_text()

    def test_dart_strategy_and_bootstrap_match_repository_version(self) -> None:
        package = self.config["packages"]["."]
        self.assertEqual(package["release-type"], "dart")
        self.assertEqual(package["changelog-path"], "CHANGELOG.md")
        self.assertFalse(package["include-component-in-tag"])
        self.assertTrue(package["include-v-in-tag"])
        self.assertEqual(package["versioning-strategy"], "default")
        self.assertEqual(
            package["pull-request-title-pattern"], "chore: release v${version}"
        )
        self.assertTrue(self.config["always-update"])
        self.assertEqual(set(self.manifest), {"."})
        stable_version = r"(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)"
        self.assertIsNotNone(re.fullmatch(stable_version, self.manifest["."]))
        pubspec_version = re.search(
            rf"^version:[ \t]*({stable_version})(?:\+[0-9]+)?[ \t]*$",
            (ROOT / "pubspec.yaml").read_text(),
            re.MULTILINE,
        )
        self.assertIsNotNone(pubspec_version)
        self.assertEqual(pubspec_version.group(1), self.manifest["."])
        self.assertEqual(
            self.config["bootstrap-sha"],
            "b98a0f368320910fd2461a2fb0f3b3246ef171a2",
        )

    def test_dart_release_type_files_and_initial_changelog_exist(self) -> None:
        self.assertRegex(
            (ROOT / "pubspec.yaml").read_text(),
            r"(?m)^version: [0-9]+\.[0-9]+\.[0-9]+(?:\+[0-9]+)?$",
            "Dart updater target missing",
        )
        changelog = (ROOT / "CHANGELOG.md").read_text()
        self.assertTrue(changelog.startswith("# Changelog\n"))

    def test_default_conventional_commit_mapping_and_precedence(self) -> None:
        for case in self.fixture:
            with self.subTest(message=case["message"]):
                self.assertEqual(
                    bump_for_conventional_commit(case["message"]),
                    case["version_bump"],
                )

        self.assertEqual(
            next_version("1.0.0", ["patch", "minor", "major"]), "2.0.0"
        )
        self.assertEqual(next_version("1.0.0", ["patch", "minor"]), "1.1.0")
        self.assertEqual(next_version("1.0.0", ["patch", None]), "1.0.1")
        self.assertIsNone(next_version("1.0.0", [None, None]))

    def test_no_release_noop_and_duplicate_fixture_run_are_idempotent(self) -> None:
        non_release_messages = [
            case["message"]
            for case in self.fixture
            if case["version_bump"] is None
        ]
        self.assertIsNone(release_pr_candidate("1.0.0", non_release_messages))

        worthy_messages = [
            "feat(profile): share an activity summary",
            "fix(sync): retry queued writes",
        ]
        first_run = release_pr_candidate("1.0.0", worthy_messages)
        duplicate_run = release_pr_candidate("1.0.0", worthy_messages)
        self.assertEqual(first_run, duplicate_run)
        self.assertEqual(first_run["title"], "chore: release v1.1.0")
        self.assertEqual(first_run["tag"], "v1.1.0")

    def test_bootstrap_chore_is_noop_and_first_worthy_commit_uses_default_mapping(self) -> None:
        # The delivery baseline after b98a0f3 is a chore-only change. It must
        # not propose an initial release; subsequent worthy commits use the
        # default Release Please precedence over the 1.0.0 manifest baseline.
        self.assertIsNone(
            release_pr_candidate(
                "1.0.0",
                ["chore(ci): freeze release contracts and signing rules"],
            )
        )
        self.assertEqual(
            release_pr_candidate("1.0.0", ["feat: first worthy change"])[
                "version"
            ],
            "1.1.0",
        )
        self.assertEqual(
            release_pr_candidate("1.0.0", ["fix: first worthy fix"])[
                "version"
            ],
            "1.0.1",
        )
        self.assertEqual(
            release_pr_candidate("1.0.0", ["docs!: first breaking change"])[
                "version"
            ],
            "2.0.0",
        )

    def test_release_workflow_uses_job_scoped_builtin_token_on_main_push(self) -> None:
        text = self.release_workflow_text
        assert_push_main_only(self, text)
        workflow_permissions = re.search(r"(?ms)^permissions:\n(.*?)(?=^[^\s#]|\Z)", text)
        self.assertIsNotNone(workflow_permissions)
        self.assertEqual(workflow_permissions.group(1).strip(), "contents: read")
        jobs_section = re.search(r"(?ms)^jobs:\n(.*)\Z", text)
        self.assertIsNotNone(jobs_section)
        jobs = re.findall(r"(?m)^  ([\w-]+):\s*$", jobs_section.group(1))
        self.assertEqual(jobs, ["release-please"])
        job_match = re.search(r"(?ms)^  release-please:\n(.*?)(?=^  [\w-]+:\n|\Z)", text)
        self.assertIsNotNone(job_match)
        job = job_match.group(1)
        self.assertRegex(job, r"(?m)^    environment: release-automation$")
        permissions = re.search(r"(?ms)^    permissions:\n(.*?)(?=^    [\w-]+:|\Z)", job)
        self.assertIsNotNone(permissions)
        permission_lines = [line.strip() for line in permissions.group(1).splitlines()
                            if line.strip() and not line.lstrip().startswith("#")]
        self.assertEqual(permission_lines, ["contents: write", "issues: write", "pull-requests: write"])
        steps = re.findall(r"(?ms)^      - (.*?)(?=^      - |\Z)", job)
        self.assertEqual(len(steps), 1, "only Release Please may receive the write token")
        step = steps[0]
        self.assertIn(f"uses: {RELEASE_PLEASE_ACTION}", step)
        self.assertIn("token: ${{ github.token }}", step)
        self.assertIn("config-file: .release-please-config.json", step)
        self.assertIn("manifest-file: .release-please-manifest.json", step)
        self.assertEqual(text.count("${{ github.token }}"), 1)
        self.assertNotRegex(text, r"(?i)create-github-app-token|release_app_|secrets\.|private-key:")

    def test_release_pr_ci_trigger_is_static(self) -> None:
        ci_path = ROOT / ".github/workflows/ci.yml"
        self.assertTrue(ci_path.exists(), "CI workflow is expected from Subtask 2")
        ci_text = ci_path.read_text()
        self.assertRegex(
            ci_text,
            r"(?ms)^on:\s*\n\s+pull_request:\s*\n\s+branches:\s*\n\s+- main(?:\s|$)",
        )
        self.assertNotRegex(
            ci_text,
            r"(?m)^\s*environment\s*:",
            "PR/default-branch CI must not declare any privileged GitHub Environment",
        )
        self.assertNotRegex(
            ci_text,
            r"(?m)^\s*environment\s*:",
            "PR/default-branch CI must not declare any privileged GitHub Environment",
        )

    def test_release_contract_runs_in_ci_security(self) -> None:
        ci_text = (ROOT / ".github/workflows/ci.yml").read_text()
        security = re.search(r"(?ms)^  security:\n(.*?)(?=^  [\w-]+:\n|\Z)", ci_text)
        self.assertIsNotNone(security)
        self.assertRegex(
            security.group(1),
            r"(?m)^          python3 test/release-version/test_release_version_contract\.py$",
        )

    def test_platform_tag_push_and_manual_dispatch_triggers(self) -> None:
        platforms_text = (ROOT / ".github/workflows/release-platforms.yml").read_text()
        trigger = re.search(r"(?ms)^on:\n(.*?)(?=^[^\s#]|\Z)", platforms_text)
        self.assertIsNotNone(trigger)
        self.assertEqual(trigger.group(1).strip(), "push:\n    tags:\n      - v*.*.*\n  workflow_dispatch:")
        self.assertTrue(self.config["packages"]["."]["include-v-in-tag"])
        self.assertFalse(self.config["packages"]["."]["include-component-in-tag"])


if __name__ == "__main__":
    unittest.main(verbosity=2)
