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

import JExtractSwiftLib
import SwiftJavaConfigurationShared
import Testing

@Suite
struct JNIProtocolDefaultMethodTests {
  private var config: Configuration {
    var config = Configuration()
    config.enableJavaCallbacks = true
    return config
  }

  private let source = """
    public protocol Methods {
      func seed() -> Int32
      func add(_ value: Int32) -> Int32
      func total() -> Int32
    }
    extension Methods {
      public func add(_ renamed: Int32) -> Int32 { seed() + renamed }
      public func total() -> Int32 { add(2) }
    }
    """

  @Test("Requirement defaults become Java default methods")
  func javaDefaultMethods() throws {
    try assertOutput(
      input: source,
      config: config,
      .jni,
      .java,
      detectChunkByInitialLines: 1,
      expectedChunks: [
        """
        public interface Methods extends SwiftDowncastable {
          ...
          public int seed();
          ...
          public default int add(int value) {
            return SwiftModule.$default$Methods$add(value, this);
          }
          ...
          public default int total() {
            return SwiftModule.$default$Methods$total(this);
          }
        }
        """,
        """
        public final class SwiftModule {
          ...
          static native int $default$Methods$add(int value, java.lang.Object receiver$);
          ...
          static native int $default$Methods$total(java.lang.Object receiver$);
          ...
        }
        """,
      ]
    )
  }

  @Test("All defaults call the Swift extension on the shared concrete callback box")
  func swiftDefaultReceivers() throws {
    let receiver = "(_Java_Methods_Box(_javaMethodsInterface: JavaMethods(javaThis: receiver$!, environment: environment)) as any SwiftJavaMethodsWrapper)"

    try assertOutput(
      input: source,
      config: config,
      .jni,
      .swift,
      detectChunkByInitialLines: 1,
      expectedChunks: [
        """
        protocol SwiftJavaMethodsWrapper: Methods {
          var _javaMethodsInterface: JavaMethods { get }
          @_nonoverride func add(_ value: Int32) -> Int32
          @_nonoverride func total() -> Int32
        }
        """,
        """
        extension SwiftJavaMethodsWrapper {
          ...
          @_implements(Methods, add(_:))
          func java$add(_ value: Int32) -> Int32 {
            ...
            return _javaMethodsInterface.add(value)
          }
          ...
          @_implements(Methods, total())
          func java$total() -> Int32 {
            ...
            return _javaMethodsInterface.total()
          }
        }
        """,
        """
        @_cdecl("Java_com_example_swift_SwiftModule__00024default_00024Methods_00024add__ILjava_lang_Object_2")
          ...
          return \(receiver).add(Int32(fromJNI: value, in: environment)).getJNILocalRefValue(in: environment)
        """,
        """
        @_cdecl("Java_com_example_swift_SwiftModule__00024default_00024Methods_00024total__Ljava_lang_Object_2")
          ...
          return \(receiver).total().getJNILocalRefValue(in: environment)
        """,
      ]
    )
  }

  @Test("Default method for one overload")
  func overloadedDefaults() throws {
    let source = """
      public protocol Recorder {
        func record(id: Int64)
        func record(index: Int64)
      }
      extension Recorder {
        public func record(index: Int64) {}
      }
      """
    try assertOutput(
      input: source,
      config: config,
      .jni,
      .java,
      detectChunkByInitialLines: 1,
      expectedChunks: [
        "public void recordId(long id);",
        """
        public default void recordIndex(long index) {
          SwiftModule.$default$Recorder$recordIndex(index, this);
        }
        """,
      ]
    )
    try assertOutput(
      input: source,
      config: config,
      .jni,
      .swift,
      expectedChunks: [
        "@_nonoverride func record(index: Int64)",
        """
        @_implements(Recorder, record(index:))
        func java$record(index: Int64) {
        """,
      ],
      notExpectedChunks: [
        "@_nonoverride func record(id: Int64)",
        "@_implements(Recorder, record(id:))",
      ]
    )
  }

  @Test("Disabled callbacks do not acquire default bridges")
  func disabledCallbacks() throws {
    var config = config
    config.enableJavaCallbacks = false
    try assertOutput(
      input: source,
      config: config,
      .jni,
      .java,
      expectedChunks: [
        "public int add(int value);",
      ],
      notExpectedChunks: [
        "public default int add(int value) {",
      ]
    )
  }

  @Test("Unsupported default implementations remain abstract in Java")
  func unsupportedDefaults() throws {
    try assertOutput(
      input: """
        public protocol Callback {
          func conditionalMessage() -> String
          func load() async -> String
        }
        extension Callback where Self: AnyObject {
          public func conditionalMessage() -> String { "conditional" }
        }
        extension Callback {
          public func load() async -> String { "async" }
        }

        public protocol ClosureCallback {
          func run(_ body: () -> Void)
        }
        extension ClosureCallback {
          public func run(_ body: () -> Void) { body() }
        }

        public protocol PropertyCallback {
          func message() -> String
          var value: Int64 { get }
        }
        extension PropertyCallback {
          public func message() -> String { "default" }
          public var value: Int64 { 42 }
        }
        """,
      config: config,
      .jni,
      .java,
      expectedChunks: [
        "public java.lang.String conditionalMessage();",
        "public java.util.concurrent.CompletableFuture<java.lang.String> load();",
        "public void run(java.lang.Runnable body);",
        "public java.lang.String message();",
        "public long getValue();",
      ],
      notExpectedChunks: [
        "public default ",
      ]
    )
  }
}
