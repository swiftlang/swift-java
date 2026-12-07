//===----------------------------------------------------------------------===//
//
// This source file is part of the Swift.org open source project
//
// Copyright (c) 2026 Apple Inc. and the Swift.org project authors
// Licensed under Apache License v2.0
//
// See LICENSE.txt for license information
// See CONTRIBUTORS.txt for the list of Swift.org project authors
//
// SPDX-License-Identifier: Apache-2.0
//
//===----------------------------------------------------------------------===//

package utilities

import org.gradle.api.Project
import org.gradle.api.provider.Provider
import java.io.File

internal fun Project.swiftRuntimeLibraryPaths(): Provider<List<String>> =
    providers.exec {
        workingDir(projectDir)
        commandLine("swiftc", "-print-target-info")
    }.standardOutput.asText.map { targetInfo ->
        json.decodeFromString<SwiftcTargetInfo>(targetInfo).paths.runtimeLibraryPaths
    }

internal fun swiftBuildLibraryPaths(rootDir: File?, forTests: Boolean = false): List<String> {
    val osName = System.getProperty("os.name")
    val osArch = System.getProperty("os.arch")
    val isLinux = osName.lowercase().contains("linux")
    val base = if (rootDir == null) "" else "${rootDir}/"

    val triple = if (isLinux) {
        val arch = if (osArch == "amd64" || osArch == "x86_64") "x86_64" else osArch
        "${arch}-unknown-linux-gnu"
    } else {
        val arch = if (osArch == "aarch64") "arm64" else osArch
        "${arch}-apple-macosx"
    }

    // Native build system: .build/<triple>/<config>/
    val nativeConfigurations = if (forTests) listOf("debug", "release") else listOf("release", "debug")
    val nativeBuildPaths: List<String> = nativeConfigurations.flatMap { configuration ->
        val path = "${base}.build/${triple}/$configuration"
        if (forTests) listOf(path, "../../$path") else listOf("$path/")
    }

    // swift-build: .build/out/Products/<Config>[-<os>]/
    val swiftBuildConfigs = if (isLinux) {
        listOf("Debug-linux", "Release-linux")
    } else {
        listOf("Debug", "Release")
    }
    val swiftBuildRoot = "${base}.build/out/Products"
    val swiftBuildPaths: List<String> = if (forTests) {
        listOf(swiftBuildRoot, "../../$swiftBuildRoot").flatMap { root ->
            swiftBuildConfigs.map { config -> "$root/$config" }
        }
    } else {
        swiftBuildConfigs.map { config ->
            "$swiftBuildRoot/$config/"
        }
    }

    return nativeBuildPaths + swiftBuildPaths
}

fun Project.javaLibraryPaths(rootDir: File?): List<String> {
    return swiftBuildLibraryPaths(rootDir) + swiftRuntimeLibraryPaths().get()
}
