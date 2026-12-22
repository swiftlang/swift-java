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
        nonisolated(unsafe) let task$inputs = (globalResultSink, selfPointer$value, item$value, other$value)
        let task$body: @Sendable () async -> Void = {
          let (globalResultSink, selfPointer$value, item$value, other$value) = task$inputs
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
        let task$body: @Sendable () async -> Void = {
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
        let pair_0$holder = SwiftJava.JavaObjectHolder(object: pair_0!, environment: environment)
        let pair_0$callback: () -> Void = {
          let environment = try! JavaVirtualMachine.shared().environment()
          return withExtendedLifetime(pair_0$holder) { holder in
            let pair_0 = holder.object
            let class$ = environment.swiftInterface.GetObjectClass(environment, pair_0)
        ...
        let pair$value = (pair_0$callback, pair_1$.pointee, String(fromJNI: pair_2, in: environment))
        ...
        let task$body: @Sendable () async -> Void = {
          let (globalResultSink, pair$value) = task$inputs
          let swiftResult$ = await SwiftModule.run(pair$value)
        """
      ],
      notExpectedChunks: [
        "DeleteGlobalRef(deferEnvironment, pair_0)",
        "NewGlobalRef(environment, pair_2)",
      ]
    )
  }

  @Test("An async call retains throwing and escaping callbacks through their own wrappers")
  func asyncThrowingAndEscapingCallbacks() throws {
    try assertOutput(
      input: """
        public func install(_ get: () throws -> Int64, _ notify: @escaping (Int64) -> Void) async throws
        """,
      .jni,
      .swift,
      detectChunkByInitialLines: 1,
      expectedChunks: [
        """
        let get$callback: () throws -> Int64 = {
          let environment = try! JavaVirtualMachine.shared().environment()
          return try withExtendedLifetime(get$holder) { holder in
          ...
            try environment.rethrowPendingJavaException()
        ...
        let notify$callback: (Int64) -> Void = {
          ...
          let javaInterface_notify$ = JavaSwiftModule_install_notify(javaThis: notify, environment: environment)
        ...
          try await SwiftModule.install(get$value, notify$value)
        """
      ],
      notExpectedChunks: [
        "NewGlobalRef(environment, notify)",
        "let notify$holder",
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
