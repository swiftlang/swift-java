//===----------------------------------------------------------------------===//
//
// This source file is part of the Swift.org open source project
//
// Copyright (c) 2024 Apple Inc. and the Swift.org project authors
// Licensed under Apache License v2.0
//
// See LICENSE.txt for license information
// See CONTRIBUTORS.txt for the list of Swift.org project authors
//
// SPDX-License-Identifier: Apache-2.0
//
//===----------------------------------------------------------------------===//

import java.io.*
import utilities.swiftBuildLibraryPaths
import utilities.swiftRuntimeLibraryPaths

plugins {
    java
}

java {
    toolchain {
        languageVersion = JavaLanguageVersion.of((gradle.extra.properties["swiftJavaJdk"] as? Int) ?: 25)
    }
}

repositories {
    mavenCentral()
}

internal class SwiftLibraryPathArgumentProvider(
    private val projectDirectory: File,
    @get:Input val runtimeLibraryPaths: Provider<List<String>>
) : CommandLineArgumentProvider {
    @get:Input
    val buildLibraryPaths: List<String>
        get() = swiftBuildLibraryPaths(projectDirectory, forTests = true)

    override fun asArguments(): Iterable<String> {
        val libraryPath = (buildLibraryPaths + runtimeLibraryPaths.get()).joinToString(File.pathSeparator)
        return listOf("-Djava.library.path=$libraryPath")
    }
}

// Configure paths for native (Swift) libraries
tasks.test {
    jvmArgs("--enable-native-access=ALL-UNNAMED")
    jvmArgumentProviders.add(
        SwiftLibraryPathArgumentProvider(
            projectDirectory = project.projectDir,
            runtimeLibraryPaths = project.swiftRuntimeLibraryPaths()
        )
    )
}

tasks.withType<Test>().configureEach {
    this.testLogging {
        this.showStandardStreams = true
    }
}

// Validate javadoc for html/syntax/reference correctness but skip "missing" (no comment) warnings
tasks.withType<Javadoc> {
    (options as StandardJavadocDocletOptions).addStringOption("Xdoclint:all,-missing", "-quiet")
}
