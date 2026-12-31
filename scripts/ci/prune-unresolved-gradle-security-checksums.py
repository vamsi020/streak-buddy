#!/usr/bin/env python3
"""Normalize below-floor/non-stable checksums only for modules covered by Gradle proof."""

from __future__ import annotations

import argparse
import re
import sys
import xml.etree.ElementTree as ET
from pathlib import Path


NAMESPACE = "https://schema.gradle.org/dependency-verification"
FLOOR_BY_MODULE = {
    ("com.google.guava", "guava"): "33.7.2-jre",
    ("org.bitbucket.b_c", "jose4j"): "0.9.6",
    ("org.jdom", "jdom2"): "2.0.6.1",
    ("org.bouncycastle", "bcpkix-jdk18on"): "1.85",
    ("org.bouncycastle", "bcprov-jdk18on"): "1.85",
    ("org.bouncycastle", "bcutil-jdk18on"): "1.85",
}
FLOOR_BY_GROUP = {"io.netty": "4.1.137.Final"}
REQUIRED_PATCHED_MODULES = set(FLOOR_BY_MODULE) | {
    ("io.netty", "netty-codec"),
    ("io.netty", "netty-handler"),
}


def version_parts(version: str, floor: str) -> list[int]:
    """Parse only stable version spellings supported by the affected modules."""
    numeric_pattern = r"([0-9]+(?:\.[0-9]+)*)"
    if floor.endswith("-jre"):
        stable_pattern = rf"{numeric_pattern}-jre"
    elif floor.endswith(".Final"):
        stable_pattern = r"([0-9]+\.[0-9]+\.[0-9]+)\.Final"
    else:
        stable_pattern = numeric_pattern
    match = re.fullmatch(stable_pattern, version)
    if match is None:
        raise ValueError(f"Unsupported stable dependency version format: {version}")
    return [int(part) for part in match.group(1).split(".")]


def compare_versions(left: str, right: str) -> int:
    left_parts = version_parts(left, right)
    right_parts = version_parts(right, right)
    for index in range(max(len(left_parts), len(right_parts))):
        left_part = left_parts[index] if index < len(left_parts) else 0
        right_part = right_parts[index] if index < len(right_parts) else 0
        if left_part != right_part:
            return -1 if left_part < right_part else 1
    return 0


def read_resolution_proof(path: Path) -> dict[tuple[str, str], list[str]]:
    lines = path.read_text(encoding="utf-8").splitlines()
    if not lines or lines[0] != "streak-buddy-gradle-security-proof-v2":
        raise ValueError("Gradle security resolution proof is absent or has an unsupported format.")
    required_coverage = {
        "androidLintUtpBuildscript\tverified",
        "flutterIncludedBuild\tverified",
    }
    if not required_coverage.issubset(lines):
        raise ValueError("Android or Flutter included-build configuration coverage is missing from the proof.")
    netty_count_lines = [line for line in lines if line.startswith("nettyModuleCount\t")]
    if len(netty_count_lines) != 1:
        raise ValueError("Netty module count is missing or duplicated in the proof.")
    try:
        expected_netty_modules = int(netty_count_lines[0].split("\t", maxsplit=1)[1])
    except (IndexError, ValueError) as error:
        raise ValueError("Netty module count is malformed in the proof.") from error
    if expected_netty_modules < 0:
        raise ValueError("Netty module count cannot be negative.")
    resolved: dict[tuple[str, str], list[str]] = {}
    for line in lines[3:]:
        if line in required_coverage or line.startswith("nettyModuleCount\t"):
            continue
        parts = line.split("\t")
        if len(parts) != 3:
            raise ValueError("Malformed Gradle security resolution proof line.")
        module, floor, versions = parts
        key_parts = module.split(":")
        if len(key_parts) != 2 or not all(key_parts) or not versions:
            raise ValueError(f"Incomplete resolved module proof for {module}.")
        key = (key_parts[0], key_parts[1])
        if key in resolved:
            raise ValueError(f"Duplicate resolved module proof for {module}.")
        selected_versions = versions.split(",")
        effective_floor = FLOOR_BY_MODULE.get(key)
        if effective_floor is None and key[0] in FLOOR_BY_GROUP:
            effective_floor = FLOOR_BY_GROUP[key[0]]
        if effective_floor is None:
            raise ValueError(f"No patched floor is defined for resolved module {module}.")
        if floor != effective_floor:
            raise ValueError(f"Proof floor for {module} does not match expected floor {effective_floor}.")
        for version in selected_versions:
            try:
                comparison = compare_versions(version, effective_floor)
            except ValueError as error:
                raise ValueError(
                    f"Gradle selected {module} with unsupported version {version}: {error}"
                ) from error
            if comparison < 0:
                raise ValueError(f"Gradle selected {module} below {effective_floor}: {selected_versions}")
        resolved[key] = selected_versions

    proven_netty_modules = sum(1 for group, _ in resolved if group == "io.netty")
    if proven_netty_modules != expected_netty_modules:
        raise ValueError(
            f"Netty module proof is incomplete: expected {expected_netty_modules}, found {proven_netty_modules}."
        )

    missing = REQUIRED_PATCHED_MODULES - resolved.keys()
    if missing:
        formatted = ", ".join(f"{group}:{name}" for group, name in sorted(missing))
        raise ValueError("Patched resolved modules are missing from the proof: " + formatted)
    return resolved


def prune(path: Path, proof_path: Path) -> int:
    resolved = read_resolution_proof(proof_path)
    ET.register_namespace("", NAMESPACE)
    ET.register_namespace("xsi", "http://www.w3.org/2001/XMLSchema-instance")
    tree = ET.parse(path)
    root = tree.getroot()
    components = root.find(f"{{{NAMESPACE}}}components")
    if components is None:
        raise ValueError("Gradle verification metadata has no components inventory.")

    seen_patched: set[tuple[str, str]] = set()
    removable: list[ET.Element] = []
    for component in components.findall(f"{{{NAMESPACE}}}component"):
        group = component.get("group", "")
        name = component.get("name", "")
        version = component.get("version", "")
        key = (group, name)
        floor = FLOOR_BY_MODULE.get(key, FLOOR_BY_GROUP.get(group))
        if floor is None:
            continue
        if group in FLOOR_BY_GROUP and key not in resolved:
            # Unknown Netty modules are outside the enumerated resolution proof; retain their
            # checksums rather than assuming the scoped verification tasks covered them.
            continue
        try:
            comparison = compare_versions(version, floor)
        except ValueError:
            # The verified resolution proof excludes non-stable selections; their checksum entries
            # are stale requests and must not survive as accepted security-floor metadata.
            removable.append(component)
            continue
        if comparison < 0:
            removable.append(component)
        elif key in REQUIRED_PATCHED_MODULES:
            seen_patched.add(key)

    missing = REQUIRED_PATCHED_MODULES - seen_patched
    if missing:
        formatted = ", ".join(f"{group}:{name}" for group, name in sorted(missing))
        raise ValueError("Patched resolved checksum entries are missing: " + formatted)

    for component in removable:
        components.remove(component)
    if removable:
        tree.write(path, encoding="UTF-8", xml_declaration=True)
        with path.open("a", encoding="UTF-8") as metadata:
            metadata.write("\n")
    return len(removable)


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("metadata", type=Path, help="Gradle verification-metadata.xml")
    parser.add_argument("proof", type=Path, help="Output from :app:verifySecurityDependencyFloors")
    args = parser.parse_args()
    try:
        removed = prune(args.metadata, args.proof)
    except (OSError, ET.ParseError, ValueError) as error:
        print(f"Gradle metadata cleanup failed: {error}", file=sys.stderr)
        return 2
    print(f"Removed {removed} below-floor or non-stable, unselected checksum component(s).")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
