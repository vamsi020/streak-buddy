#!/usr/bin/env python3
"""Independent black-box checks for the public release workflow contracts.

These tests inspect only the checked-in workflow/configuration contracts, the
public scripts/ci/release-contract.sh CLI, and release documentation. They do
not call GitHub, use credentials, create releases, or rely on workflow internals.

Prerequisite: Python 3 and the third-party PyYAML package (`import yaml`) must
already be available; this suite does not install dependencies or configure CI.
Run with `python3 test/ci/test_release_workflow_blackbox.py`.
"""

from __future__ import annotations

import json
import os
import re
import subprocess
import tempfile
import unittest
from pathlib import Path
from typing import Any

import yaml


ROOT = Path(__file__).resolve().parents[2]
PLATFORMS_PATH = ROOT / ".github/workflows/release-platforms.yml"
VERSION_PATH = ROOT / ".github/workflows/release-version.yml"
CI_PATH = ROOT / ".github/workflows/ci.yml"
DOCS_PATH = ROOT / "docs/ci-and-releases.md"
CONTRACT_CLI = ROOT / "scripts/ci/release-contract.sh"
TEST_SHA = "0123456789abcdef0123456789abcdef01234567"
OTHER_SHA = "89abcdef0123456789abcdef0123456789abcdef"


def load_workflow(path: Path) -> dict[str, Any]:
    # BaseLoader avoids YAML 1.1 treating the GitHub Actions key `on` as bool.
    parsed = yaml.load(path.read_text(), Loader=yaml.BaseLoader)
    if not isinstance(parsed, dict):
        raise AssertionError(f"Expected a YAML mapping in {path}")
    return parsed


def all_steps(workflow: dict[str, Any], job_name: str) -> list[dict[str, Any]]:
    steps = workflow["jobs"][job_name].get("steps", [])
    if not isinstance(steps, list):
        raise AssertionError(f"Expected steps for job {job_name}")
    return steps


def checkout_indexes(steps: list[dict[str, Any]]) -> list[int]:
    return [
        index
        for index, step in enumerate(steps)
        if str(step.get("uses", "")).startswith("actions/checkout@")
    ]


def expression_value(expression: str, values: dict[str, str]) -> str:
    match = re.fullmatch(r"\$\{\{\s*github\.([a-z_]+)\s*}}", expression)
    if match:
        return values.get(match.group(1), "")
    return expression


def run_shell_step(
    step: dict[str, Any],
    values: dict[str, str],
    *,
    cwd: Path = ROOT,
    extra_env: dict[str, str] | None = None,
    fake_git_sha: str | None = None,
    mock_flutter: bool = False,
    isolate_cwd: bool = False,
) -> subprocess.CompletedProcess[str]:
    """Run a public workflow `run:` body with isolated state and mocked git."""
    script = str(step["run"])
    for key, value in values.items():
        script = script.replace("${{ github." + key + " }}", value)
    with tempfile.TemporaryDirectory(prefix="release-workflow-qa-") as temp_dir:
        temp = Path(temp_dir)
        fake_bin = temp / "bin"
        fake_bin.mkdir()
        git = fake_bin / "git"
        git.write_text(
            "#!/bin/sh\n"
            "if [ -n \"${MOCK_GIT_MARKER:-}\" ]; then : > \"$MOCK_GIT_MARKER\"; fi\n"
            "if [ \"${1:-}\" = rev-parse ] && [ \"${2:-}\" = HEAD ]; then\n"
            "  printf '%s\\n' \"${MOCK_GIT_SHA:-}\"\n"
            "  exit 0\n"
            "fi\n"
            "echo 'unexpected mocked git command' >&2\n"
            "exit 97\n"
        )
        git.chmod(0o755)
        if mock_flutter:
            flutter = fake_bin / "flutter"
            flutter.write_text(
                "#!/bin/sh\n"
                "mkdir -p build/app/outputs/bundle/release\n"
                "printf 'black-box fixture\\n' > build/app/outputs/bundle/release/app-release.aab\n"
            )
            flutter.chmod(0o755)
        marker = temp / "git-called"
        env = os.environ.copy()
        env.update(
            {
                "PATH": f"{fake_bin}:{env.get('PATH', '/usr/bin:/bin')}",
                "MOCK_GIT_MARKER": str(marker),
                "GITHUB_OUTPUT": str(temp / "github-output"),
                "GITHUB_STEP_SUMMARY": str(temp / "step-summary"),
                "RUNNER_TEMP": str(temp),
            }
        )
        if fake_git_sha is not None:
            env["MOCK_GIT_SHA"] = fake_git_sha
        for key, value in (step.get("env") or {}).items():
            env[str(key)] = expression_value(str(value), values)
        if extra_env:
            env.update(extra_env)
        completed = subprocess.run(
            ["bash", "-euo", "pipefail", "-c", script],
            cwd=temp if isolate_cwd else cwd,
            env=env,
            text=True,
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
            check=False,
        )
        completed.mock_git_called = marker.exists()  # type: ignore[attr-defined]
        completed.github_output = (temp / "github-output").read_text() if (temp / "github-output").exists() else ""  # type: ignore[attr-defined]
        return completed


def get_validate_release_step(workflow: dict[str, Any]) -> dict[str, Any]:
    for step in all_steps(workflow, "validate-release"):
        body = str(step.get("run", ""))
        if "release-contract.sh" in body and "validate-release" in body:
            return step
    raise AssertionError("Workflow has no public release-contract.sh validation step")


def invoke_contract(*args: str) -> subprocess.CompletedProcess[str]:
    return subprocess.run(
        ["bash", str(CONTRACT_CLI), *args],
        cwd=ROOT,
        text=True,
        stdout=subprocess.PIPE,
        stderr=subprocess.PIPE,
        check=False,
    )


class ReleaseWorkflowBlackBoxTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls) -> None:
        cls.platforms = load_workflow(PLATFORMS_PATH)
        cls.version = load_workflow(VERSION_PATH)
        cls.ci = load_workflow(CI_PATH)
        cls.docs = DOCS_PATH.read_text()

    def test_ci_paths_filter_checks_out_source_before_filter_without_persisted_token(self) -> None:
        triggers = self.ci.get("on", {})
        self.assertIn("pull_request", triggers)
        self.assertIn("push", triggers)
        self.assertEqual(triggers["push"].get("branches"), ["main"])

        changes = self.ci["jobs"]["changes"]
        steps = changes["steps"]
        checkouts = [
            (index, step)
            for index, step in enumerate(steps)
            if str(step.get("uses", "")).startswith("actions/checkout@")
        ]
        path_filters = [
            (index, step)
            for index, step in enumerate(steps)
            if str(step.get("uses", "")).startswith("dorny/paths-filter@")
        ]
        self.assertEqual(len(checkouts), 1)
        self.assertEqual(len(path_filters), 1)
        checkout_index, checkout = checkouts[0]
        filter_index, path_filter = path_filters[0]
        self.assertLess(checkout_index, filter_index, "checkout must precede dorny on push and PR events")
        self.assertEqual(checkout.get("with", {}).get("persist-credentials"), "false")
        self.assertIn("filters", path_filter.get("with", {}))
        self.assertNotIn("predicate-quantifier", path_filter.get("with", {}))

    def test_ci_keeps_read_only_permissions_and_existing_pr_client_classification(self) -> None:
        self.assertEqual(self.ci.get("permissions", {}).get("contents"), "read")
        for job_name, job in self.ci.get("jobs", {}).items():
            with self.subTest(job=job_name):
                permissions = job.get("permissions", {})
                self.assertTrue(
                    all(value in {"read", "none"} for value in permissions.values()),
                    f"CI job {job_name} must not grant write permissions",
                )
                self.assertNotIn("environment", job, f"CI job {job_name} must not request a privileged environment")

        changes = self.ci["jobs"]["changes"]
        self.assertEqual(
            changes.get("permissions"),
            {"contents": "read", "pull-requests": "read"},
        )
        paths_step = next(
            step for step in changes["steps"]
            if str(step.get("uses", "")).startswith("dorny/paths-filter@")
        )
        filter_text = str(paths_step.get("with", {}).get("filters", ""))
        self.assertRegex(filter_text, r"(?m)^\s*client:")
        for path_pattern in (
            "lib/**", "assets/**", "test/**", "integration_test/**", "android/**",
            "ios/**", "web/**", "pubspec.yaml", "pubspec.lock", "analysis_options.yaml",
            ".metadata", ".github/actions/**", ".github/workflows/ci.yml",
            "scripts/ci/release-contract.sh", "scripts/ci/require-client-checks.sh",
        ):
            with self.subTest(path_pattern=path_pattern):
                self.assertIn(f"'{path_pattern}'", filter_text)

        self.assertEqual(
            changes.get("outputs", {}).get("client"),
            "${{ steps.paths.outputs.client }}",
        )
        client_build_if = str(self.ci["jobs"]["client-build"].get("if", ""))
        ios_build_if = str(self.ci["jobs"]["ios-build"].get("if", ""))
        for expression in (client_build_if, ios_build_if):
            with self.subTest(condition=expression):
                self.assertIn("github.event_name == 'push'", expression)
                self.assertIn("needs.changes.outputs.client == 'true'", expression)
        aggregate = self.ci["jobs"]["client"]
        self.assertIn("client-build", aggregate.get("needs", []))
        self.assertIn("ios-build", aggregate.get("needs", []))
        client_changed = aggregate["steps"][-1].get("env", {}).get("CLIENT_CHANGED", "")
        self.assertIn("needs.changes.outputs.client == 'true'", str(client_changed))

    def test_release_please_uses_only_least_privilege_github_token(self) -> None:
        workflow = self.version
        triggers = workflow.get("on", {})
        self.assertIn("push", triggers)
        self.assertEqual(triggers["push"].get("branches"), ["main"])

        job = workflow["jobs"]["release-please"]
        # GitHub's workflow-syntax reference enumerates supported `permissions`
        # keys without a repository `metadata` key; its GITHUB_TOKEN reference
        # describes that token as a GitHub App installation access token, and
        # GitHub's App permission reference lists repository metadata as a
        # read-only permission for installation access tokens. The public
        # project release docs record that metadata read is implicit. Therefore
        # assert the three configurable write grants here, not an unsupported
        # `metadata: read` YAML entry.
        # References (reviewed 2027-01-02):
        # - https://docs.github.com/en/actions/reference/workflows-and-actions/workflow-syntax#permissions
        # - https://docs.github.com/en/actions/concepts/security/github_token
        # - https://docs.github.com/en/rest/authentication/permissions-required-for-github-apps#repository-permissions-for-metadata
        self.assertEqual(
            job.get("permissions"),
            {
                "contents": "write",
                "issues": "write",
                "pull-requests": "write",
            },
        )
        self.assertIn("metadata read is implicit", self.docs.lower())
        self.assertEqual(workflow.get("permissions", {}).get("contents"), "read")

        steps = job["steps"]
        release_please = [
            step
            for step in steps
            if "release-please-action@" in str(step.get("uses", ""))
        ]
        self.assertEqual(len(release_please), 1)
        self.assertEqual(release_please[0].get("with", {}).get("token"), "${{ github.token }}")
        token_references = [
            (index, key, value)
            for index, step in enumerate(steps)
            for key, value in (step.get("with") or {}).items()
            if key == "token"
        ]
        self.assertEqual(len(token_references), 1, "GITHUB_TOKEN must go only to Release Please")
        self.assertEqual(token_references[0][2], "${{ github.token }}")
        self.assertNotRegex(VERSION_PATH.read_text(), r"(?i)(create-github-app-token|RELEASE_APP_ID|RELEASE_APP_PRIVATE_KEY)")

    def test_platform_dispatch_retains_tag_push_and_adds_manual_exact_ref(self) -> None:
        triggers = self.platforms.get("on", {})
        self.assertEqual(triggers.get("push", {}).get("tags"), ["v*.*.*"])
        self.assertIn("workflow_dispatch", triggers)
        self.assertEqual(set(triggers), {"push", "workflow_dispatch"})

        docs = self.docs
        self.assertIn("gh workflow run release-platforms.yml --ref v1.2.3", docs)
        self.assertRegex(docs, r"(?is)(first|initial).{0,80}(dispatch|run|bootstrap)")
        self.assertRegex(docs, r"(?is)empty.{0,100}gh run list.{0,120}(does not prove|not proof|not evidence)")

    def test_non_tag_dispatch_rejects_before_checkout_or_environment(self) -> None:
        steps = all_steps(self.platforms, "validate-release")
        checkouts = checkout_indexes(steps)
        self.assertEqual(len(checkouts), 1)
        checkout_index = checkouts[0]
        self.assertNotIn("environment", self.platforms["jobs"]["validate-release"])

        # Only a pre-checkout run step receiving github.ref_type can reject a
        # branch ref. Execute it with branch input and a mocked git tripwire.
        guard_candidates = []
        for index, step in enumerate(steps[:checkout_index]):
            if "run" not in step:
                continue
            step_env = step.get("env") or {}
            receives_ref_type = any(
                "github.ref_type" in str(value) for value in step_env.values()
            ) or "github.ref_type" in str(step["run"])
            if receives_ref_type:
                guard_candidates.append((index, step))
        self.assertTrue(guard_candidates, "A ref_type guard must execute before checkout")
        _, guard = guard_candidates[0]
        values = {
            "ref_type": "branch",
            "ref": "refs/heads/main",
            "ref_name": "main",
            "sha": TEST_SHA,
            "run_number": "17",
        }
        completed = run_shell_step(guard, values)
        self.assertNotEqual(completed.returncode, 0, "branch dispatch must fail closed")
        self.assertFalse(completed.mock_git_called, "branch rejection must not resolve/checkout Git state")
        self.assertRegex((completed.stdout + completed.stderr).lower(), r"(tag|ref|branch)")

    def test_tag_dispatch_guard_allows_tag_then_validates_workflow_tuple(self) -> None:
        steps = all_steps(self.platforms, "validate-release")
        checkouts = checkout_indexes(steps)
        self.assertEqual(len(checkouts), 1)
        checkout_index = checkouts[0]
        guards = [
            step
            for step in steps[:checkout_index]
            if "run" in step
            and (
                any("github.ref_type" in str(value) for value in (step.get("env") or {}).values())
                or "github.ref_type" in str(step["run"])
            )
        ]
        self.assertTrue(guards, "Exact tag dispatch must pass an explicit ref_type guard")
        tag_values = {
            "ref_type": "tag",
            "ref": "refs/tags/v1.0.0",
            "ref_name": "v1.0.0",
            "sha": TEST_SHA,
            "run_number": "17",
        }
        guard_result = run_shell_step(guards[0], tag_values)
        self.assertEqual(guard_result.returncode, 0, guard_result.stderr)
        self.assertFalse(guard_result.mock_git_called, "ref-type guard is pre-checkout")

        validate = get_validate_release_step(self.platforms)
        result = run_shell_step(
            validate,
            tag_values,
            fake_git_sha=TEST_SHA,
        )
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(
            result.github_output.strip().splitlines(),
            ["version=1.0.0", f"commit_sha={TEST_SHA}", "build_number=17"],
        )

    def test_tag_checkout_and_all_platform_jobs_use_validated_exact_sha(self) -> None:
        validate_steps = all_steps(self.platforms, "validate-release")
        checkout = next(validate_steps[index] for index in checkout_indexes(validate_steps))
        self.assertEqual(checkout.get("with", {}).get("ref"), "${{ github.ref }}")
        self.assertEqual(checkout.get("with", {}).get("persist-credentials"), "false")

        for job_name in ("android", "ios", "web"):
            with self.subTest(job=job_name):
                job = self.platforms["jobs"][job_name]
                self.assertIn("validate-release", job.get("needs", []))
                job_checkouts = [step for step in job.get("steps", []) if str(step.get("uses", "")).startswith("actions/checkout@")]
                self.assertEqual(len(job_checkouts), 1)
                self.assertEqual(
                    job_checkouts[0].get("with", {}).get("ref"),
                    "${{ needs.validate-release.outputs.commit_sha }}",
                )
                self.assertEqual(job_checkouts[0].get("with", {}).get("persist-credentials"), "false")

    def test_public_cli_accepts_stable_tuple_and_normalizes_full_sha(self) -> None:
        with tempfile.TemporaryDirectory(prefix="release-cli-qa-") as temp_dir:
            pubspec = Path(temp_dir) / "pubspec.yaml"
            pubspec.write_text("name: qa_fixture\nversion: 1.0.0+42\n")
            upper_sha = TEST_SHA.upper()
            result = invoke_contract(
                "validate-release",
                "--tag",
                "v1.0.0",
                "--tag-sha",
                upper_sha,
                "--sha",
                TEST_SHA,
                "--build-number",
                "1",
                "--pubspec",
                str(pubspec),
            )
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(
            json.loads(result.stdout),
            {"version": "1.0.0", "commit_sha": TEST_SHA, "native_build_number": 1},
        )

    def test_public_cli_rejects_tag_sha_version_and_build_number_mismatches(self) -> None:
        with tempfile.TemporaryDirectory(prefix="release-cli-invalid-qa-") as temp_dir:
            pubspec = Path(temp_dir) / "pubspec.yaml"
            pubspec.write_text("name: qa_fixture\nversion: 1.0.0+42\n")
            base = [
                "validate-release",
                "--tag",
                "v1.0.0",
                "--tag-sha",
                TEST_SHA,
                "--sha",
                TEST_SHA,
                "--build-number",
                "1",
                "--pubspec",
                str(pubspec),
            ]
            cases = [
                ("tag version mismatch", ["--tag", "v1.0.1"]),
                ("tag target SHA mismatch", ["--tag-sha", OTHER_SHA]),
                ("selected SHA mismatch", ["--sha", OTHER_SHA]),
                ("short SHA", ["--sha", TEST_SHA[:39]]),
                ("zero build number", ["--build-number", "0"]),
                ("maximum + 1", ["--build-number", "2100000001"]),
                ("non-decimal build number", ["--build-number", "1e3"]),
            ]
            for label, replacement in cases:
                with self.subTest(case=label):
                    args = base.copy()
                    for i in range(0, len(replacement), 2):
                        option, value = replacement[i : i + 2]
                        args[args.index(option) + 1] = value
                    result = invoke_contract(*args)
                    self.assertNotEqual(result.returncode, 0, f"accepted invalid case: {label}")
                    self.assertNotIn(TEST_SHA, result.stderr, "validation errors must not echo source values")

    def test_public_cli_enforces_semver_edges_and_native_build_boundaries(self) -> None:
        with tempfile.TemporaryDirectory(prefix="release-cli-boundary-qa-") as temp_dir:
            pubspec = Path(temp_dir) / "pubspec.yaml"
            for version in ("0.0.0", "1.2.3+0", "999999999.0.0"):
                with self.subTest(valid_version=version):
                    pubspec.write_text(f"name: qa_fixture\nversion: {version}\n")
                    result = invoke_contract("version", "--pubspec", str(pubspec))
                    self.assertEqual(result.returncode, 0, result.stderr)
                    self.assertEqual(result.stdout.strip(), version.split("+", 1)[0])

            for version in ("01.2.3", "1.02.3", "1.2.03", "1.2.3-rc.1"):
                with self.subTest(invalid_version=version):
                    pubspec.write_text(f"name: qa_fixture\nversion: {version}\n")
                    result = invoke_contract("version", "--pubspec", str(pubspec))
                    self.assertNotEqual(result.returncode, 0, f"accepted non-stable version {version}")

            pubspec.write_text("name: qa_fixture\nversion: 1.0.0\n")
            for number in ("1", "2100000000", "0001"):
                with self.subTest(valid_build_number=number):
                    result = invoke_contract(
                        "validate-release", "--tag", "v1.0.0", "--tag-sha", TEST_SHA,
                        "--sha", TEST_SHA, "--build-number", number, "--pubspec", str(pubspec),
                    )
                    self.assertEqual(result.returncode, 0, result.stderr)
            for number in ("", "-1", "+1", "2100000001", "99999999999"):
                with self.subTest(invalid_build_number=number):
                    result = invoke_contract(
                        "validate-release", "--tag", "v1.0.0", "--tag-sha", TEST_SHA,
                        "--sha", TEST_SHA, "--build-number", number, "--pubspec", str(pubspec),
                    )
                    self.assertNotEqual(result.returncode, 0, f"accepted build number {number!r}")

    def test_web_is_artifact_only_and_native_platforms_share_run_number(self) -> None:
        validate_step = get_validate_release_step(self.platforms)
        validate_env = validate_step.get("env", {})
        self.assertIn("github.run_number", str(validate_env).lower())
        self.assertIn("github.sha", str(validate_env).lower())

        for job_name in ("android", "ios"):
            with self.subTest(native_job=job_name):
                steps = all_steps(self.platforms, job_name)
                build_step = next(
                    step for step in steps
                    if "run" in step and (
                        "flutter build appbundle" in str(step["run"])
                        or "TestFlight" in str(step.get("name", ""))
                    )
                )
                self.assertIn("needs.validate-release.outputs.build_number", str(build_step))

        web = self.platforms["jobs"]["web"]
        self.assertNotIn("environment", web)
        web_runs = "\\n".join(str(step.get("run", "")) for step in web.get("steps", []))
        web_actions = "\\n".join(str(step.get("uses", "")) for step in web.get("steps", []))
        self.assertIn("flutter build web", web_runs)
        self.assertIn("web-metadata", web_runs)
        self.assertIn("actions/upload-artifact@", web_actions)
        self.assertNotRegex(web_actions, r"(?i)(deploy-pages|github-release|release-action)")
        web_commands = "\\n".join(
            line for line in web_runs.splitlines()
            if line.strip() and not line.lstrip().startswith("echo ")
        )
        self.assertNotRegex(web_commands, r"(?i)(fastlane|play upload|altool|notarytool|\\bdeploy\\b)")

    def test_mobile_jobs_are_gated_and_public_submission_stubs_fail_closed(self) -> None:
        for job_name, expected_step in (
            ("android", "Build signed Android AAB and upload to Play internal track"),
            ("ios", "Archive signed iOS IPA and upload to TestFlight"),
        ):
            with self.subTest(job=job_name):
                job = self.platforms["jobs"][job_name]
                self.assertEqual(job.get("if"), "vars.ENABLE_MOBILE_STORE_UPLOADS == 'true'")
                self.assertIn("validate-release", job.get("needs", []))
                self.assertEqual(job.get("environment"), "mobile-internal")
                step = next(step for step in job["steps"] if step.get("name") == expected_step)
                dummy_mobile_credentials = {
                    "ANDROID_KEYSTORE_BASE64": "Zg==",
                    "ANDROID_KEYSTORE_PASSWORD": "qa-dummy-password",
                    "ANDROID_KEY_ALIAS": "qa-dummy-alias",
                    "ANDROID_KEY_PASSWORD": "qa-dummy-key-password",
                    "GOOGLE_PLAY_SERVICE_ACCOUNT_JSON": "{}",
                } if job_name == "android" else {}
                result = run_shell_step(
                    step,
                    {},
                    extra_env=dummy_mobile_credentials,
                    mock_flutter=(job_name == "android"),
                    isolate_cwd=True,
                )
                self.assertNotEqual(result.returncode, 0, "unimplemented provider submission must fail closed")
                self.assertRegex((result.stdout + result.stderr).lower(), r"(requires|requires|setup|provision)")

    def test_release_docs_describe_external_controls_and_no_app_path(self) -> None:
        docs = self.docs.lower()
        self.assertIn("github_token", docs)
        self.assertRegex(docs, r"(?is)(approval-required|approval required|approve).{0,180}(workflow|run|pull request)")
        self.assertRegex(docs, r"(?is)(branch|ruleset).{0,160}(required|review|external)")
        self.assertRegex(docs, r"(?is)(environment|protected ref).{0,160}(external|cannot detect|not enforce|maintainer)")
        self.assertRegex(docs, r"(?is)(not enforce|cannot detect|does not enforce|external prerequisite)")
        self.assertRegex(docs, r"(?is)(no|without|remove).{0,50}(github app|app private key)")

    def test_workflows_do_not_claim_github_token_tag_push_as_downstream_trigger(self) -> None:
        triggers = self.platforms.get("on", {})
        self.assertEqual(set(triggers), {"push", "workflow_dispatch"})
        self.assertNotIn("workflow_run", triggers)
        docs = self.docs.lower()
        self.assertIn(
            "github does not trigger downstream workflows from token-created push/tag events",
            docs,
        )

    def test_external_protection_docs_avoid_stale_absence_claims(self) -> None:
        docs = self.docs.lower()
        self.assertRegex(docs, r"(?is)protected.{0,100}(tag|ref).{0,200}(reviewer|approval|external)")
        self.assertRegex(docs, r"(?is)(cannot|does not|not).{0,80}(detect|enforce|guarantee).{0,120}(environment|protection|reviewer|branch)")
        self.assertRegex(docs, r"(?is)(mandatory|must|before enabling).{0,120}(external|maintainer|protection|reviewer)")

        # User-confirmed repository settings now include main review/check
        # requirements and release-automation reviewer/ref restrictions. Keep
        # docs QA about durable external-control responsibilities and workflow
        # limits; reject only obsolete unqualified claims that these settings
        # are presently absent. This test does not infer live GitHub state.
        stale_absence_claims = (
            r"(?i)the current ruleset has zero required checks",
            r"(?i)the current ruleset has zero required approving reviews",
            r"(?i)the current ruleset has neither requirements configured",
            r"(?i)release-automation.{0,80}currently has no configured protections",
            r"(?i)release-automation.{0,80}has no configured protections",
        )
        for stale_claim in stale_absence_claims:
            with self.subTest(stale_claim=stale_claim):
                self.assertNotRegex(docs, stale_claim)



if __name__ == "__main__":
    unittest.main(verbosity=2)
