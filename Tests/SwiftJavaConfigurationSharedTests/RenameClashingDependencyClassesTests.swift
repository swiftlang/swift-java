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

import SwiftJavaConfigurationShared
import Testing

@Suite
struct RenameClashingDependencyClassesTests {

  /// This module extends the dependency's `ValueInDependencyModule`, so both have a Java class of that name.
  @Test
  func renamesDependencyClassAndItsNestedClasses() {
    var config = Configuration()
    config.classes = [
      "com.example.swift.ValueInDependencyModule": "JavaValueInDependencyModule",
      "com.example.swift.dep.ValueInDependencyModule": "JavaValueInDependencyModule",
      "com.example.swift.dep.ValueInDependencyModule$Case": "JavaValueInDependencyModule.Case",
      "com.example.swift.MySwiftLibrary": "JavaMySwiftLibrary",
    ]

    let renamed = config.renameClashingDependencyClasses(
      ["com.example.swift.dep.ValueInDependencyModule": "MySwiftDependencyLibrary"],
      swiftTypePrefix: "Java",
    )

    #expect(
      config.classes == [
        "com.example.swift.ValueInDependencyModule": "JavaValueInDependencyModule",
        "com.example.swift.dep.ValueInDependencyModule": "JavaMySwiftDependencyLibrary_ValueInDependencyModule",
        "com.example.swift.dep.ValueInDependencyModule$Case": "JavaMySwiftDependencyLibrary_ValueInDependencyModule.Case",
        "com.example.swift.MySwiftLibrary": "JavaMySwiftLibrary",
      ]
    )
    #expect(
      renamed == [
        .init(
          javaName: "com.example.swift.dep.ValueInDependencyModule",
          oldSwiftName: "JavaValueInDependencyModule",
          newSwiftName: "JavaMySwiftDependencyLibrary_ValueInDependencyModule",
        ),
        .init(
          javaName: "com.example.swift.dep.ValueInDependencyModule$Case",
          oldSwiftName: "JavaValueInDependencyModule.Case",
          newSwiftName: "JavaMySwiftDependencyLibrary_ValueInDependencyModule.Case",
        ),
      ]
    )
  }

  /// Without a clash, the dependency's classes keep the names other code already uses.
  @Test
  func keepsDependencyClassesThatDontClash() {
    var config = Configuration()
    config.classes = [
      "com.example.swift.MySwiftLibrary": "JavaMySwiftLibrary",
      "com.example.swift.dep.ValueInDependencyModule": "JavaValueInDependencyModule",
    ]
    let before = config.classes

    let renamed = config.renameClashingDependencyClasses(
      ["com.example.swift.dep.ValueInDependencyModule": "MySwiftDependencyLibrary"],
      swiftTypePrefix: "Java",
    )

    #expect(renamed.isEmpty)
    #expect(config.classes == before)
  }

  /// A nested class of a dependency class can't make it clash: only top-level classes are compared.
  @Test
  func dependencyNestedClassesDontCountAsThisModulesClasses() {
    var config = Configuration()
    config.classes = [
      "com.example.swift.dep.Outer": "JavaOuter",
      "com.example.swift.dep.Outer$Inner": "JavaOuter.Inner",
    ]

    let renamed = config.renameClashingDependencyClasses(
      ["com.example.swift.dep.Outer": "Dep"],
      swiftTypePrefix: "Java",
    )

    #expect(renamed.isEmpty)
  }
}
