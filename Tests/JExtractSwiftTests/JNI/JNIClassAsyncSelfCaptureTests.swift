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
struct JNIAsyncSelfCaptureTests {

  @Test("Async methods load the receiver and wrapped arguments before starting the task")
  func classAsyncMethod_swift() throws {
    try assertOutput(
      input: """
        public class MyClass {
          public func compute(_ item: MyClass, _ other: MyClass?) async -> Int64 { 42 }
        }
        """,
      .jni,
      .swift,
      detectChunkByInitialLines: 1,
      expectedChunks: [
        """
        @_cdecl("Java_com_example_swift_MyClass__00024compute__JJJLorg_swift_swiftkit_core_SwiftAsyncResultSink_2")
        ...
        let item$value = item$.pointee
        let other$value = other$?.pointee
        ...
        let selfPointer$value = selfPointer$.pointee
        ...
        nonisolated(unsafe) let task$body: () async -> Void = {
        ...
        let swiftResult$ = await selfPointer$value.compute(item$value, other$value)
        """
      ]
    )
  }

  @Test("Tuple elements, arrays and protocol arguments are loaded before the async call")
  func asyncCompositeArguments() throws {
    try assertOutput(
      input: """
        public class Item {}
        public protocol Named { func name() -> String }
        public func read(_ pair: (Item, Item), _ items: [Item], _ named: some Named) async -> String
        """,
      .jni,
      .swift,
      detectChunkByInitialLines: 1,
      expectedChunks: [
        """
        let pair$value = (pair_0$.pointee, pair_1$.pointee)
        let items$value = [Int64](fromJNI: items, in: environment).map( { (pointer$) in
        ...
          return pointer$$.pointee
        ...
        let named$value = namedswiftObject$
        ...
        nonisolated(unsafe) let task$body: () async -> Void = {
        ...
          let swiftResult$ = await SwiftModule.read(pair$value, items$value, named$value)
        """
      ]
    )
  }

  @Test("An async tuple can mix a Swift value and a Java callback")
  func asyncTupleWithCallback() throws {
    try assertOutput(
      input: """
        public class Item {}
        public func run(_ pair: (() -> Void, Item, String)) async -> Int64
        """,
      .jni,
      .swift,
      detectChunkByInitialLines: 1,
      expectedChunks: [
        """
        let pair_1$value = pair_1$.pointee
        let pair_2$value = String(fromJNI: pair_2, in: environment)
        let pair_0 = environment.swiftInterface.NewGlobalRef(environment, pair_0)
        ...
        nonisolated(unsafe) let task$body: () async -> Void = {
        ...
          deferEnvironment.swiftInterface.DeleteGlobalRef(deferEnvironment, pair_0)
        ...
          let swiftResult$ = await SwiftModule.run(({
            let environment = try! JavaVirtualMachine.shared().environment()
            let class$ = environment.swiftInterface.GetObjectClass(environment, pair_0)
        ...
          , pair_1$value, pair_2$value))
        """
      ],
      notExpectedChunks: [
        "NewGlobalRef(environment, pair_2)"
      ]
    )
  }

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

  @Test("Import: protocol box async method captures loaded existential (Swift)")
  func protocolBoxAsyncMethod_swift() throws {
    try assertOutput(
      input: """
        public protocol Worker {
          func work() async -> Int64
        }
        """,
      .jni,
      .swift,
      detectChunkByInitialLines: 1,
      expectedChunks: [
        """
        @_cdecl("Java_com_example_swift_WorkerBox__00024work__JJLorg_swift_swiftkit_core_SwiftAsyncResultSink_2")
        ...
        let selfPointer$value = selfPointerExistential$
        ...
        let swiftResult$ = await selfPointer$value.work()
        """
      ],
      notExpectedChunks: [
        "selfPointerExistentialUnsafeSendable$",
        "nonisolated(unsafe) let selfTypePointerUnsafeSendable$",
      ]
    )
  }

  @Test("Import: generic class async method captures the receiver (Swift)")
  func genericClassAsyncMethod_swift() throws {
    try assertOutput(
      input: """
        public class Box<T> {
          public func compute() async -> Int64 { 42 }
        }
        """,
      .jni,
      .swift,
      detectChunkByInitialLines: 1,
      expectedChunks: [
        """
        extension Box: _SwiftModule_Box_opener {
        ...
        let selfPointer$value = selfPointer$.pointee
        ...
        let swiftResult$ = await selfPointer$value.compute()
        """
      ],
      notExpectedChunks: [
        "selfTypePointerUnsafeSendable$"
      ]
    )
  }
}
