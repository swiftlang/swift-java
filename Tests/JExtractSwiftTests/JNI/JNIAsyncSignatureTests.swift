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
struct JNIAsyncSignatureTests {
  @Test("Async calls cannot write back to a closed arena or borrow a released JNI buffer")
  func skipsBorrowedAsyncStorage() throws {
    try assertOutput(
      input: """
        public struct Counter {
          public func read() async -> Int64 { 42 }
          public mutating func increment() async {}
          public func update(_ value: inout Int64) async {}
          public func consume(_ bytes: UnsafeRawBufferPointer) async {}
        }
        """,
      .jni,
      .java,
      expectedChunks: [
        "public java.util.concurrent.CompletableFuture<java.lang.Long> read() {"
      ],
      notExpectedChunks: ["$increment(", "$update(", "$consume("]
    )
  }

  @Test("Only synchronous downcalls can invoke a mutating getter")
  func mutatingAccessors() throws {
    try assertOutput(
      input: """
        public actor Owner {}
        public struct Counter {
          public var current: Int64 { get async { 42 } }
          public var next: Int64 { mutating get async { 42 } }
          public var immediate: Int64 { mutating get { 42 } }
          public subscript(_ index: Int64) -> Int64 { mutating get async { index } }
          public mutating func reset(_ owner: isolated Owner) {}
        }
        """,
      .jni,
      .swift,
      expectedChunks: [
        "@_cdecl(\"Java_com_example_swift_Counter__00024getCurrent__JLorg_swift_swiftkit_core_SwiftAsyncResultSink_2\")",
        "return selfPointer$.pointee.immediate.getJNILocalRefValue(in: environment)",
      ],
      notExpectedChunks: ["__00024getNext__", "__00024getSubscript__", "__00024reset__"]
    )
  }
}
