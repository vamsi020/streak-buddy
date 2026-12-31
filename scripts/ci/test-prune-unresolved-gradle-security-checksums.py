#!/usr/bin/env python3
"""Tests proof-scoped cleanup of below-floor and non-stable security-tooling checksums."""

from __future__ import annotations

import subprocess
import importlib.util
import sys
import tempfile
import unittest
import xml.etree.ElementTree as ET
from pathlib import Path


ROOT = Path(__file__).resolve().parents[2]
PRUNER = ROOT / "scripts/ci/prune-unresolved-gradle-security-checksums.py"
NS = "https://schema.gradle.org/dependency-verification"
SPEC = importlib.util.spec_from_file_location("gradle_security_pruner", PRUNER)
assert SPEC is not None and SPEC.loader is not None
PRUNER_MODULE = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(PRUNER_MODULE)


def component(group: str, name: str, version: str) -> str:
    return (
        f'<component group="{group}" name="{name}" version="{version}">'
        f'<artifact name="{name}-{version}.jar"><sha256 value="deadbeef" origin="test"/>'
        "</artifact></component>"
    )


def resolution_proof(
    guava_version: str = "33.7.2-jre",
    netty_codec_version: str = "4.1.137.Final",
) -> str:
    return "\n".join(
        [
            "streak-buddy-gradle-security-proof-v2",
            "androidLintUtpBuildscript\tverified",
            "flutterIncludedBuild\tverified",
            "nettyModuleCount\t3",
            f"com.google.guava:guava\t33.7.2-jre\t{guava_version}",
            f"io.netty:netty-codec\t4.1.137.Final\t{netty_codec_version}",
            "io.netty:netty-handler\t4.1.137.Final\t4.1.137.Final",
            "io.netty:netty-buffer\t4.1.137.Final\t4.1.137.Final",
            "org.bitbucket.b_c:jose4j\t0.9.6\t0.9.6",
            "org.jdom:jdom2\t2.0.6.1\t2.0.6.1",
            "org.bouncycastle:bcpkix-jdk18on\t1.85\t1.85",
            "org.bouncycastle:bcprov-jdk18on\t1.85\t1.85",
            "org.bouncycastle:bcutil-jdk18on\t1.85\t1.85",
        ]
    )


class PruneGradleMetadataTest(unittest.TestCase):
    def test_prunes_only_below_floor_entries_and_keeps_complete_patched_inventory(self) -> None:
        inventory = "".join(
            [
                component("com.google.guava", "guava", "33.3.1-jre"),
                component("com.google.guava", "guava", "33.7.2-jre"),
                component("io.netty", "netty-handler", "4.1.110.Final"),
                component("io.netty", "netty-handler", "4.1.137.Final"),
                component("io.netty", "netty-codec", "4.1.110.Final"),
                component("io.netty", "netty-codec", "4.1.137.Final"),
                component("io.netty", "netty-codec", "4.1.138.Final"),
                component("io.netty", "netty-codec", "4.1.137-RC1"),
                component("io.netty", "netty-codec", "4.2.0-SNAPSHOT"),
                component("io.netty", "netty-buffer", "4.1.110.Final"),
                component("io.netty", "netty-buffer", "4.2.0-RC1"),
                component("io.netty", "netty-buffer", "4.1.137.Final"),
                component("io.netty", "netty-transport", "4.1.110.Final"),
                component("io.netty", "netty-transport", "4.2.0-RC1"),
                component("io.netty", "netty-transport", "4.1.137.Final"),
                component("org.bitbucket.b_c", "jose4j", "0.9.5"),
                component("org.bitbucket.b_c", "jose4j", "0.9.6"),
                component("org.jdom", "jdom2", "2.0.6"),
                component("org.jdom", "jdom2", "2.0.6.1"),
                component("org.bouncycastle", "bcpkix-jdk18on", "1.85"),
                component("org.bouncycastle", "bcprov-jdk18on", "1.85"),
                component("org.bouncycastle", "bcutil-jdk18on", "1.85"),
                component("example", "unchanged", "1.0"),
            ]
        )
        with tempfile.TemporaryDirectory() as directory:
            metadata = Path(directory) / "verification-metadata.xml"
            proof = Path(directory) / "security-dependency-floors.tsv"
            proof.write_text(resolution_proof(), encoding="utf-8")
            metadata.write_text(
                f'<?xml version="1.0"?><verification-metadata xmlns="{NS}">'
                f"<configuration/><components>{inventory}</components></verification-metadata>",
                encoding="utf-8",
            )
            result = subprocess.run(
                [sys.executable, str(PRUNER), str(metadata), str(proof)],
                text=True,
                capture_output=True,
                check=False,
            )
            self.assertEqual(result.returncode, 0, result.stderr)
            self.assertIn("Removed 9 below-floor", result.stdout)

            root = ET.parse(metadata).getroot()
            remaining = {
                (node.get("group"), node.get("name"), node.get("version"))
                for node in root.findall(f"{{{NS}}}components/{{{NS}}}component")
            }
            self.assertNotIn(("com.google.guava", "guava", "33.3.1-jre"), remaining)
            self.assertNotIn(("io.netty", "netty-handler", "4.1.110.Final"), remaining)
            self.assertNotIn(("io.netty", "netty-codec", "4.1.110.Final"), remaining)
            self.assertNotIn(("io.netty", "netty-codec", "4.1.137-RC1"), remaining)
            self.assertNotIn(("io.netty", "netty-codec", "4.2.0-SNAPSHOT"), remaining)
            self.assertNotIn(("io.netty", "netty-buffer", "4.1.110.Final"), remaining)
            self.assertNotIn(("io.netty", "netty-buffer", "4.2.0-RC1"), remaining)
            self.assertNotIn(("org.bitbucket.b_c", "jose4j", "0.9.5"), remaining)
            self.assertNotIn(("org.jdom", "jdom2", "2.0.6"), remaining)
            self.assertIn(("com.google.guava", "guava", "33.7.2-jre"), remaining)
            self.assertIn(("io.netty", "netty-handler", "4.1.137.Final"), remaining)
            self.assertIn(("io.netty", "netty-codec", "4.1.137.Final"), remaining)
            self.assertIn(("io.netty", "netty-codec", "4.1.138.Final"), remaining)
            self.assertIn(("io.netty", "netty-buffer", "4.1.137.Final"), remaining)
            # netty-transport is absent from the proof, so even non-stable entries remain untouched.
            self.assertIn(("io.netty", "netty-transport", "4.1.110.Final"), remaining)
            self.assertIn(("io.netty", "netty-transport", "4.2.0-RC1"), remaining)
            self.assertIn(("io.netty", "netty-transport", "4.1.137.Final"), remaining)
            self.assertIn(("org.bitbucket.b_c", "jose4j", "0.9.6"), remaining)
            self.assertIn(("org.jdom", "jdom2", "2.0.6.1"), remaining)
            self.assertIn(("example", "unchanged", "1.0"), remaining)

    def test_fails_if_resolution_proof_is_absent(self) -> None:
        with tempfile.TemporaryDirectory() as directory:
            metadata = Path(directory) / "verification-metadata.xml"
            proof = Path(directory) / "security-dependency-floors.tsv"
            metadata.write_text(
                f'<verification-metadata xmlns="{NS}"><configuration/><components/>'
                "</verification-metadata>",
                encoding="utf-8",
            )
            proof.write_text("", encoding="utf-8")
            result = subprocess.run(
                [sys.executable, str(PRUNER), str(metadata), str(proof)],
                text=True,
                capture_output=True,
                check=False,
            )
            self.assertEqual(result.returncode, 2)
            self.assertIn("proof is absent", result.stderr)

    def test_refuses_to_prune_when_proof_reports_a_below_floor_selection(self) -> None:
        with tempfile.TemporaryDirectory() as directory:
            metadata = Path(directory) / "verification-metadata.xml"
            proof = Path(directory) / "security-dependency-floors.tsv"
            metadata.write_text(
                f'<verification-metadata xmlns="{NS}"><configuration/><components/>'
                "</verification-metadata>",
                encoding="utf-8",
            )
            proof.write_text(resolution_proof("33.3.1-jre"), encoding="utf-8")
            result = subprocess.run(
                [sys.executable, str(PRUNER), str(metadata), str(proof)],
                text=True,
                capture_output=True,
                check=False,
            )
            self.assertEqual(result.returncode, 2)
            self.assertIn("below 33.7.2-jre", result.stderr)

    def test_proof_requires_stable_floor_and_accepts_newer_stable_versions(self) -> None:
        cases = [
            ("4.1.137-RC1", False, "unsupported version"),
            ("4.2.0-RC1", False, "unsupported version"),
            ("4.2.0-beta1", False, "unsupported version"),
            ("4.1.137.Final", True, ""),
            ("4.1.138.Final", True, ""),
            ("4.2.0.Mystery", False, "unsupported version"),
            ("4.1.137.1.Final", False, "unsupported version"),
            ("not-a-version", False, "unsupported version"),
        ]
        with tempfile.TemporaryDirectory() as directory:
            proof = Path(directory) / "security-dependency-floors.tsv"
            for version, accepted, error_message in cases:
                with self.subTest(version=version):
                    proof.write_text(resolution_proof(netty_codec_version=version), encoding="utf-8")
                    if accepted:
                        resolved = PRUNER_MODULE.read_resolution_proof(proof)
                        self.assertEqual(resolved[("io.netty", "netty-codec")], [version])
                    else:
                        with self.assertRaisesRegex(ValueError, error_message):
                            PRUNER_MODULE.read_resolution_proof(proof)

    def test_proof_requires_complete_configuration_and_required_module_coverage(self) -> None:
        invalid_proofs = [
            resolution_proof().replace("androidLintUtpBuildscript\tverified\n", ""),
            resolution_proof().replace("flutterIncludedBuild\tverified\n", ""),
            resolution_proof().replace(
                "io.netty:netty-codec\t4.1.137.Final\t4.1.137.Final\n", ""
            ),
            resolution_proof().replace(
                "io.netty:netty-buffer\t4.1.137.Final\t4.1.137.Final",
                "io.netty:netty-buffer\t4.1.137.Final\t",
            ),
            resolution_proof().replace("nettyModuleCount\t3", "nettyModuleCount\tnope"),
            resolution_proof().replace(
                "io.netty:netty-buffer\t4.1.137.Final\t4.1.137.Final\n", ""
            ),
        ]
        with tempfile.TemporaryDirectory() as directory:
            proof = Path(directory) / "security-dependency-floors.tsv"
            for content in invalid_proofs:
                with self.subTest(proof=content[-100:]):
                    proof.write_text(content, encoding="utf-8")
                    with self.assertRaises(ValueError):
                        PRUNER_MODULE.read_resolution_proof(proof)


if __name__ == "__main__":
    unittest.main()
