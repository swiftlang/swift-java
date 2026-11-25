//===----------------------------------------------------------------------===//
//
// This source file is part of the Swift.org open source project
//
// Copyright (c) 2024-2026 Apple Inc. and the Swift.org project authors
// Licensed under Apache License v2.0
//
// See LICENSE.txt for license information
// See CONTRIBUTORS.txt for the list of Swift.org project authors
//
// SPDX-License-Identifier: Apache-2.0
//
//===----------------------------------------------------------------------===//

plugins {
    base
}

// ==== -----------------------------------------------------------------------
// MARK: Version
//
// Derived from git tags, so CI checkouts need the tag history (`fetch-depth: 0`):
//   - HEAD is exactly at a SemVer tag (`N.N.N` or `N.N.N-beta4`, any number of
//     digits per component, e.g. `12.12.12`)  -> that version (a release)
//   - otherwise, after a stable tag `N.N.N`     -> `N.N.(N+1)-SNAPSHOT`
//   - otherwise, after a pre-release `N.N.N-x`  -> `N.N.N-SNAPSHOT`, the release it leads up to
//   - no tags at all                            -> `0.0.1-SNAPSHOT`
//
// `-PswiftkitVersion=<version>` overrides the derived version.

// SemVer without build metadata: `N.N.N` with an optional `-pre.release` suffix
val tagPattern = Regex("""^(\d+)\.(\d+)\.(\d+)(?:-([0-9A-Za-z-]+(?:\.[0-9A-Za-z-]+)*))?$""")
val releaseTagGlob = "[0-9]*.[0-9]*.[0-9]*" // only consider release tags

fun runGit(vararg args: String): String? = try {
    val process = ProcessBuilder("git", *args)
        .directory(rootDir)
        .redirectErrorStream(false)
        .start()
    val out = process.inputStream.bufferedReader().readText().trim()
    process.errorStream.bufferedReader().readText() // drain
    if (process.waitFor() == 0 && out.isNotEmpty()) out else null
} catch (_: Exception) {
    null
}

fun computeVersion(): String {
    val exact = runGit("describe", "--exact-match", "--tags", "--match", releaseTagGlob, "HEAD")
    if (exact != null && tagPattern.matches(exact)) {
        return exact
    }
    val latest = runGit("describe", "--tags", "--abbrev=0", "--match", releaseTagGlob)
    val match = latest?.let { tagPattern.matchEntire(it) }
        ?: return "0.0.1-SNAPSHOT"
    val (major, minor, patch) = match.groupValues.drop(1).take(3).map { it.toInt() }
    val isPreRelease = match.groupValues[4].isNotEmpty()
    // After `0.10.0-beta4` the next release is `0.10.0`, after `0.9.0` it is `0.9.1`
    return if (isPreRelease) "$major.$minor.$patch-SNAPSHOT" else "$major.$minor.${patch + 1}-SNAPSHOT"
}

val computedVersion: String = providers.gradleProperty("swiftkitVersion").orNull
    ?.takeIf { it.isNotBlank() }
    ?: computeVersion()

allprojects {
    version = computedVersion
}

// `./gradlew -q printVersion` prints the resolved version
tasks.register("printVersion") {
    doLast { println(computedVersion) }
}

// ==== -----------------------------------------------------------------------
// MARK: Publishing
//
// The published modules (SwiftKitCore, SwiftKitFFM, SwiftKitNative) apply
// build-logic.java-publishing-conventions, which gives them two repositories:
//
//   ./gradlew publishAllPublicationsToStagingRepository   # to build/staging-deploy
//   ./gradlew publishAllPublicationsToSonatypeRepository  # to Maven Central
//
// The version decides where `sonatype` uploads to:
//   - `X.Y.Z`          -> the Central Portal's OSSRH Staging API. publish.yml then
//                         turns the upload into a deployment, which Central
//                         publishes as soon as it has validated it.
//   - `X.Y.Z-SNAPSHOT` -> https://central.sonatype.com/repository/maven-snapshots/
//
// Credentials and the signing key come from the environment, see RELEASING.md.
