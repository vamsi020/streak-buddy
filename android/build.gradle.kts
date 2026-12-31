import org.gradle.api.artifacts.component.ModuleComponentIdentifier

private fun stableVersionParts(version: String, floor: String): List<java.math.BigInteger> {
    val numericPattern = "([0-9]+(?:\\.[0-9]+)*)"
    val stablePattern = when {
        floor.endsWith("-jre") -> Regex("^$numericPattern-jre$")
        floor.endsWith(".Final") -> Regex("^([0-9]+\\.[0-9]+\\.[0-9]+)\\.Final$")
        else -> Regex("^$numericPattern$")
    }
    val numericVersion = stablePattern.matchEntire(version)?.groupValues?.get(1)
        ?: throw IllegalArgumentException("Unsupported stable dependency version format: $version")
    return numericVersion.split('.').map { it.toBigInteger() }
}

private fun compareStableVersions(left: String, right: String): Int {
    val leftParts = stableVersionParts(left, right)
    val rightParts = stableVersionParts(right, right)
    for (index in 0 until maxOf(leftParts.size, rightParts.size)) {
        val leftPart = leftParts.getOrElse(index) { java.math.BigInteger.ZERO }
        val rightPart = rightParts.getOrElse(index) { java.math.BigInteger.ZERO }
        if (leftPart != rightPart) return leftPart.compareTo(rightPart)
    }
    return 0
}

private fun preserveAtLeast(requested: String, patchedFloor: String): String =
    try {
        if (compareStableVersions(requested, patchedFloor) < 0) patchedFloor else requested
    } catch (_: IllegalArgumentException) {
        // Only versions in the known stable format may be preserved; qualifiers fail closed to the floor.
        patchedFloor
    }

private val patchedToolingDependencyFloors = mapOf(
    "com.google.guava:guava" to "33.7.2-jre",
    "io.netty:netty-codec" to "4.1.137.Final",
    "io.netty:netty-codec-http" to "4.1.137.Final",
    "io.netty:netty-codec-http2" to "4.1.137.Final",
    "io.netty:netty-common" to "4.1.137.Final",
    "io.netty:netty-handler" to "4.1.137.Final",
    "io.netty:netty-handler-proxy" to "4.1.137.Final",
    "org.bouncycastle:bcpkix-jdk18on" to "1.85",
    "org.bouncycastle:bcprov-jdk18on" to "1.85",
    "org.bouncycastle:bcutil-jdk18on" to "1.85",
    "org.bitbucket.b_c:jose4j" to "0.9.6",
    "org.jdom:jdom2" to "2.0.6.1",
)
private val patchedToolingGroupFloors = mapOf("io.netty" to "4.1.137.Final")

private fun patchedFloorFor(group: String, module: String): String? =
    patchedToolingDependencyFloors["$group:$module"] ?: patchedToolingGroupFloors[group]

allprojects {
    repositories {
        google()
        mavenCentral()
    }
}

val newBuildDir: Directory =
    rootProject.layout.buildDirectory
        .dir("../../build")
        .get()
rootProject.layout.buildDirectory.value(newBuildDir)

subprojects {
    val newSubprojectBuildDir: Directory = newBuildDir.dir(project.name)
    project.layout.buildDirectory.value(newSubprojectBuildDir)
}

project(":app") {
    dependencyLocking {
        lockAllConfigurations()
        lockMode = LockMode.STRICT
    }

    // Keep lint/UTP toolchain transitives at patched minimum versions:
    // Guava CVE-2026-102554 (33.7.2-jre), Netty CVE-2026-75595 and related
    // advisories (4.1.137.Final), and Bouncy Castle CVE-2025-14813/CVE-2026-8763
    // (1.85), jose4j CVE-2024-29371 (0.9.6), and JDOM CVE-2021-33813 (2.0.6.1).
    // These are minimums for the affected modules; future higher requests remain unchanged.
    configurations.configureEach {
        resolutionStrategy.eachDependency {
            val floor = patchedFloorFor(requested.group, requested.name)
            val requestedVersion = requested.version
            if (floor != null) {
                check(requestedVersion != null) {
                    "Versionless dependency request ${requested.group}:${requested.name} cannot be checked against its security floor."
                }
                useVersion(preserveAtLeast(requestedVersion, floor))
            }
        }
    }

    tasks.register("verifySecurityDependencyFloors") {
        doLast {
            check(rootProject.providers.gradleProperty("flutter.internal.agpVersion").orNull == "9.3.1") {
                "Flutter included-build AGP must remain aligned with the patched Android Gradle Plugin 9.3.1."
            }

            val comparisonCases = listOf(
                Triple("4.1.110.Final", "4.1.137.Final", "4.1.137.Final"),
                Triple("4.1.137.Final", "4.1.137.Final", "4.1.137.Final"),
                Triple("4.2.0.Final", "4.1.137.Final", "4.2.0.Final"),
                Triple("4.1.137-RC1", "4.1.137.Final", "4.1.137.Final"),
                Triple("4.2.0-SNAPSHOT", "4.1.137.Final", "4.1.137.Final"),
                Triple("4.2.0.Alpha1", "4.1.137.Final", "4.1.137.Final"),
                Triple("4.2.0-beta1", "4.1.137.Final", "4.1.137.Final"),
                Triple("4.1.137.1.Final", "4.1.137.Final", "4.1.137.Final"),
                Triple("33.4.0-jre", "33.7.2-jre", "33.7.2-jre"),
                Triple("33.7.2-jre", "33.7.2-jre", "33.7.2-jre"),
                Triple("33.8-jre", "33.7.2-jre", "33.8-jre"),
                Triple("1.79", "1.85", "1.85"),
                Triple("1.86", "1.85", "1.86"),
                Triple("2.0.6.1", "2.0.6.1", "2.0.6.1"),
                Triple("2.0.6.2", "2.0.6.1", "2.0.6.2"),
                Triple("4.2.0.Mystery", "4.1.137.Final", "4.1.137.Final"),
            )
            comparisonCases.forEach { (requested, floor, expected) ->
                check(preserveAtLeast(requested, floor) == expected) {
                    "Version floor comparison failed for $requested against $floor"
                }
            }

            val securityConfigurations = rootProject.allprojects.flatMap { securityProject ->
                securityProject.configurations
                    .filter {
                        it.name == "androidLintTool" || it.name.startsWith("unified-test-platform-")
                    }
                    .filter { it.isCanBeResolved }
                    .map { configuration -> securityProject to configuration }
            }
            check(securityConfigurations.any { (securityProject, configuration) ->
                configuration.name == "androidLintTool" && securityProject.path == ":app"
            }) {
                "Android lint tooling configuration was not discovered."
            }
            check(securityConfigurations.any { (_, configuration) ->
                configuration.name.startsWith("unified-test-platform-")
            }) {
                "Android UTP tooling configurations were not discovered."
            }
            logger.lifecycle(
                "Checking Android lint/UTP configurations: ${securityConfigurations.map { (securityProject, configuration) -> "${securityProject.path}:${configuration.name}" }.sorted().joinToString()}"
            )

            val selectedModules = securityConfigurations.flatMap { (_, configuration) ->
                    configuration.incoming.resolutionResult.allComponents.mapNotNull {
                        it.id as? ModuleComponentIdentifier
                    }
                } + rootProject.allprojects.flatMap { securityProject ->
                    securityProject.buildscript.configurations
                        .filter { it.name == "classpath" && it.isCanBeResolved }
                        .flatMap { configuration ->
                            configuration.incoming.resolutionResult.allComponents.mapNotNull {
                                it.id as? ModuleComponentIdentifier
                            }
                        }
                }

            patchedToolingDependencyFloors.forEach { (module, floor) ->
                val (group, name) = module.split(":", limit = 2)
                val versions = selectedModules
                    .filter { it.group == group && it.module == name }
                    .map { it.version }
                    .distinct()
                check(versions.isNotEmpty()) { "Expected affected tooling module $module was not resolved" }
                check(versions.all { compareStableVersions(it, floor) >= 0 }) {
                    "$module resolved below its patched floor $floor: $versions"
                }
                logger.lifecycle("$module resolved at or above $floor: ${versions.joinToString()}")
            }

            val selectedNettyVersions = selectedModules
                .filter { it.group == "io.netty" }
                .groupBy { "${it.group}:${it.module}" }
                .mapValues { (_, components) -> components.map { it.version }.distinct().sorted() }
            selectedNettyVersions.forEach { (module, versions) ->
                val floor = patchedToolingGroupFloors.getValue("io.netty")
                check(versions.all { compareStableVersions(it, floor) >= 0 }) {
                    "$module resolved below its patched floor $floor: $versions"
                }
            }
            val proofFloors = patchedToolingDependencyFloors.toMutableMap().apply {
                selectedNettyVersions.keys.forEach { putIfAbsent(it, patchedToolingGroupFloors.getValue("io.netty")) }
            }

            val proofFile = rootProject.layout.buildDirectory
                .file("reports/security-dependency-floors.tsv")
                .get()
                .asFile
            proofFile.parentFile.mkdirs()
            proofFile.writeText(
                buildString {
                    appendLine("streak-buddy-gradle-security-proof-v2")
                    appendLine("androidLintUtpBuildscript\tverified")
                    appendLine("flutterIncludedBuild\tverified")
                    appendLine("nettyModuleCount\t${selectedNettyVersions.size}")
                    proofFloors.forEach { (module, floor) ->
                        val (group, name) = module.split(":", limit = 2)
                        val versions = selectedModules
                            .filter { it.group == group && it.module == name }
                            .map { it.version }
                            .distinct()
                            .sorted()
                        appendLine("$module\t$floor\t${versions.joinToString(",")}")
                    }
                }
            )
            logger.lifecycle("Wrote resolved dependency floor proof to ${proofFile.relativeTo(rootProject.projectDir.parentFile)}")
        }
    }
}

subprojects {
    project.evaluationDependsOn(":app")
}

tasks.register<Delete>("clean") {
    delete(rootProject.layout.buildDirectory)
}
