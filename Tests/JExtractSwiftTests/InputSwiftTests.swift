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

import Foundation
import JExtractSwiftLib
import SwiftJavaConfigurationShared
import Testing

@Suite
struct InputSwiftTests {
  let fileManager = FileManager.default

  @Test(arguments: [JExtractGenerationMode.jni, .ffm])
  func loadSwiftinterface(mode: JExtractGenerationMode) throws {
    let tempDirectory: URL = fileManager.temporaryDirectory
      .appending(path: "loadSwiftinterface-\(UUID())")
    let outSwiftURL = tempDirectory.appending(path: "swift")
    let outJavaURL = tempDirectory.appending(path: "java")

    try withTemporaryFile(
      fileName: "MyDependent",
      extension: "swiftinterface",
      contents: """
        public struct Foo {}
        """,
      in: tempDirectory
    ) { swiftInterfaceURL in
      var config = Configuration()
      config.mode = mode
      config.javaPackage = "com.example"
      config.inputSwiftDirectory = swiftInterfaceURL.absoluteURL.path()
      config.swiftModule = "MySwift"
      config.outputSwiftDirectory = outSwiftURL.absoluteURL.path()
      config.outputJavaDirectory = outJavaURL.absoluteURL.path()

      try SwiftToJava(config: config, dependencyConfigs: [])
        .run()
    }

    let javaPackageRoot =
      outJavaURL
      .appending(path: "com")
      .appending(path: "example")
    let expectedSources: [URL] = [
      outSwiftURL.appending(path: "MySwiftModule+SwiftJava.swift"),
      outSwiftURL.appending(path: "MyDependent+SwiftJava.swift"),
      javaPackageRoot.appending(path: "Foo.java"),
      javaPackageRoot.appending(path: "MySwift.java"),
    ]

    for expectedSource in expectedSources {
      #expect(fileManager.fileExists(atPath: expectedSource.path()))
    }
  }

  @Test(arguments: [JExtractGenerationMode.jni, .ffm])
  func loadEmptySwiftinterface(mode: JExtractGenerationMode) throws {
    let tempDirectory: URL = fileManager.temporaryDirectory
      .appending(path: "loadEmptySwiftinterface-\(UUID())")
    let outSwiftURL = tempDirectory.appending(path: "swift")
    let outJavaURL = tempDirectory.appending(path: "java")

    try withTemporaryFile(
      fileName: "MyDependent",
      extension: "swiftinterface",
      contents: "",
      in: tempDirectory
    ) { swiftInterfaceURL in
      var config = Configuration()
      config.mode = mode
      config.writeEmptyFiles = true
      config.javaPackage = "com.example"
      config.inputSwiftDirectory = swiftInterfaceURL.absoluteURL.path()
      config.swiftModule = "MySwift"
      config.outputSwiftDirectory = outSwiftURL.absoluteURL.path()
      config.outputJavaDirectory = outJavaURL.absoluteURL.path()

      try SwiftToJava(config: config, dependencyConfigs: [])
        .run()
    }

    let javaPackageRoot =
      outJavaURL
      .appending(path: "com")
      .appending(path: "example")
    let expectedSources: [URL] = [
      outSwiftURL.appending(path: "MySwiftModule+SwiftJava.swift"),
      outSwiftURL.appending(path: "MyDependent+SwiftJava.swift"),
      javaPackageRoot.appending(path: "MySwift.java"),
    ]

    for expectedSource in expectedSources {
      #expect(fileManager.fileExists(atPath: expectedSource.path()))
    }
  }
}

extension InputSwiftTests {
  /// Extensions of a dependency module's type, in files named after neither: each extension's thunks go
  /// in its own file's output, which a build expects, not in one named after the dependency's file.
  @Test(arguments: [JExtractGenerationMode.jni, .ffm])
  func extensionOfDependencyType(mode: JExtractGenerationMode) throws {
    let tempDirectory: URL = fileManager.temporaryDirectory
      .appending(path: "extensionOfDependencyType-\(UUID())")
    let dependencyDirectory = tempDirectory.appending(path: "DependencyLib")
    let inputDirectory = tempDirectory.appending(path: "PrimaryLib")
    let outSwiftURL = tempDirectory.appending(path: "swift")
    try fileManager.createDirectory(at: dependencyDirectory, withIntermediateDirectories: true)
    try fileManager.createDirectory(at: inputDirectory, withIntermediateDirectories: true)
    try """
    public struct Payload {
      public let value: Int32
      public init(value: Int32) { self.value = value }
    }
    """.write(to: dependencyDirectory.appending(path: "Payload.swift"), atomically: true, encoding: .utf8)
    try """
    import DependencyLib

    extension Payload {
      public func doubled() -> Int32 { value * 2 }
    }
    """.write(to: inputDirectory.appending(path: "Payload+Doubling.swift"), atomically: true, encoding: .utf8)
    try """
    import DependencyLib

    extension Payload {
      public func halved() -> Int32 { value / 2 }
    }
    """.write(to: inputDirectory.appending(path: "Payload+Halving.swift"), atomically: true, encoding: .utf8)

    var dependency = Configuration()
    dependency.javaPackage = "com.example.dep"
    var config = Configuration()
    config.mode = mode
    config.javaPackage = "com.example"
    config.inputSwiftDirectory = inputDirectory.path()
    config.swiftModule = "PrimaryLib"
    config.outputSwiftDirectory = outSwiftURL.path()
    config.outputJavaDirectory = tempDirectory.appending(path: "java").path()

    try SwiftToJava(
      config: config,
      dependencyConfigs: [
        DependencyConfig(swiftModuleName: "DependencyLib", configuration: dependency, swiftSourcePaths: [dependencyDirectory])
      ]
    ).run()

    // Each extension's thunks go in the output of the file declaring it.
    let doubling = try String(contentsOf: outSwiftURL.appending(path: "Payload+Doubling+SwiftJava.swift"), encoding: .utf8)
    let halving = try String(contentsOf: outSwiftURL.appending(path: "Payload+Halving+SwiftJava.swift"), encoding: .utf8)
    #expect(doubling.contains("doubled"))
    #expect(!doubling.contains("halved"))
    #expect(halving.contains("halved"))
    #expect(!halving.contains("doubled"))
    #expect(!fileManager.fileExists(atPath: outSwiftURL.appending(path: "Payload+SwiftJava.swift").path()))

    // The type-level thunks go in the module's output, which a build expects too, and in no other.
    let typeLevelMarker =
      switch mode {
      case .jni: "typeMetadataAddressDowncall"
      case .ffm: "swiftjava_getType_PrimaryLib_Payload"
      }
    let module = try String(contentsOf: outSwiftURL.appending(path: "PrimaryLibModule+SwiftJava.swift"), encoding: .utf8)
    #expect(module.contains(typeLevelMarker))
    #expect(!doubling.contains(typeLevelMarker))
    #expect(!halving.contains(typeLevelMarker))
  }

  /// Foundation's types aren't declared in this module either, but their thunks stay in
  /// `Foundation+SwiftJava.swift`, which a build expects.
  @Test(arguments: [JExtractGenerationMode.jni, .ffm])
  func foundationTypesKeepTheirOutput(mode: JExtractGenerationMode) throws {
    let tempDirectory: URL = fileManager.temporaryDirectory
      .appending(path: "foundationTypesKeepTheirOutput-\(UUID())")
    let inputDirectory = tempDirectory.appending(path: "PrimaryLib")
    let outSwiftURL = tempDirectory.appending(path: "swift")
    try fileManager.createDirectory(at: inputDirectory, withIntermediateDirectories: true)
    try """
    import Foundation

    public func makeData() -> Data { Data() }
    """.write(to: inputDirectory.appending(path: "Bytes.swift"), atomically: true, encoding: .utf8)

    var config = Configuration()
    config.mode = mode
    config.javaPackage = "com.example"
    config.inputSwiftDirectory = inputDirectory.path()
    config.swiftModule = "PrimaryLib"
    config.outputSwiftDirectory = outSwiftURL.path()
    config.outputJavaDirectory = tempDirectory.appending(path: "java").path()

    try SwiftToJava(config: config, dependencyConfigs: []).run()

    let thunks = try String(contentsOf: outSwiftURL.appending(path: "Foundation+SwiftJava.swift"), encoding: .utf8)
    #expect(thunks.contains("Thunks for Data"))
    #expect(!fileManager.fileExists(atPath: outSwiftURL.appending(path: "FAKE_FOUNDATION_DATA+SwiftJava.swift").path()))
  }
}
