//===----------------------------------------------------------------------===//
//
// This source file is part of the Swift.org open source project
//
// Copyright (c) 2025 Apple Inc. and the Swift.org project authors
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
struct JNIAsyncTests {

  @Test("Import: async -> Void (Java, CompletableFuture)")
  func completableFuture_asyncVoid_java() throws {
    try assertOutput(
      input: "public func asyncVoid() async",
      .jni,
      .java,
      detectChunkByInitialLines: 2,
      expectedChunks: [
        """
        /**
         * Downcall to Swift:
         * {@snippet lang=swift :
         * public func asyncVoid() async
         * }
         */
        public static java.util.concurrent.CompletableFuture<java.lang.Void> asyncVoid() {
          org.swift.swiftkit.core.SwiftAsyncResultSink<java.lang.Void, java.lang.Void> resultSink$ = org.swift.swiftkit.core.SwiftAsyncResultSink.create((futureResult$) -> {
            return futureResult$;
          }
          );
          SwiftModule.$asyncVoid(resultSink$);
          return resultSink$.future();
        }
        """,
        """
        private static native void $asyncVoid(org.swift.swiftkit.core.SwiftAsyncResultSink<java.lang.Void, java.lang.Void> result_sink);
        """,
      ]
    )
  }

  @Test("Import: async -> Void (Swift, CompletableFuture)")
  func completableFuture_asyncVoid_swift() throws {
    try assertOutput(
      input: "public func asyncVoid() async",
      .jni,
      .swift,
      detectChunkByInitialLines: 1,
      expectedChunks: [
        """
        @_cdecl("Java_com_example_swift_SwiftModule__00024asyncVoid__Lorg_swift_swiftkit_core_SwiftAsyncResultSink_2")
        public func Java_com_example_swift_SwiftModule__00024asyncVoid__Lorg_swift_swiftkit_core_SwiftAsyncResultSink_2(environment: UnsafeMutablePointer<JNIEnv?>!, thisClass: jclass, result_sink: jobject?) {
          nonisolated(unsafe) let globalResultSink = environment.interface.NewGlobalRef(environment, result_sink)
          var task: Task<Void, Never>? = nil
          #if swift(>=6.2)
            if #available(macOS 26.0, iOS 26.0, watchOS 26.0, tvOS 26.0, *) {
              task = Task.immediate {
                var environment = try! JavaVirtualMachine.shared().environment()
                defer {
                  let deferEnvironment = try! JavaVirtualMachine.shared().environment()
                  deferEnvironment.interface.DeleteGlobalRef(deferEnvironment, globalResultSink)
                }
                await SwiftModule.asyncVoid()
                environment = try! JavaVirtualMachine.shared().environment()
                if SwiftJavaRuntimeSupport.SwiftAsyncResultSink.isDone(globalResultSink, in: environment) { return }
                SwiftJavaRuntimeSupport.SwiftAsyncResultSink.complete(globalResultSink, nil, in: environment)
              }
            }
          #endif
          if task == nil {
            task = Task {
              var environment = try! JavaVirtualMachine.shared().environment()
              defer {
                let deferEnvironment = try! JavaVirtualMachine.shared().environment()
                deferEnvironment.interface.DeleteGlobalRef(deferEnvironment, globalResultSink)
              }
              await SwiftModule.asyncVoid()
              environment = try! JavaVirtualMachine.shared().environment()
              if SwiftJavaRuntimeSupport.SwiftAsyncResultSink.isDone(globalResultSink, in: environment) { return }
              SwiftJavaRuntimeSupport.SwiftAsyncResultSink.complete(globalResultSink, nil, in: environment)
            }
          }
          SwiftJavaRuntimeSupport.SwiftAsyncResultSink.bind(task!, to: result_sink, in: environment)
        }
        """
      ]
    )
  }

  @Test("Import: async throws -> Void (Java, CompletableFuture)")
  func completableFuture_asyncThrowsVoid_java() throws {
    try assertOutput(
      input: "public func async() async throws",
      .jni,
      .java,
      detectChunkByInitialLines: 2,
      expectedChunks: [
        """
        /**
         * Downcall to Swift:
         * {@snippet lang=swift :
         * public func async() async throws
         * }
         */
        public static java.util.concurrent.CompletableFuture<java.lang.Void> async() {
          org.swift.swiftkit.core.SwiftAsyncResultSink<java.lang.Void, java.lang.Void> resultSink$ = org.swift.swiftkit.core.SwiftAsyncResultSink.create((futureResult$) -> {
            return futureResult$;
          }
          );
          SwiftModule.$async(resultSink$);
          return resultSink$.future();
        }
        """,
        """
        private static native void $async(org.swift.swiftkit.core.SwiftAsyncResultSink<java.lang.Void, java.lang.Void> result_sink);
        """,
      ]
    )
  }

  @Test("Import: async throws -> Void (Swift, CompletableFuture)")
  func completableFuture_asyncThrowsVoid_swift() throws {
    try assertOutput(
      input: "public func async() async throws",
      .jni,
      .swift,
      detectChunkByInitialLines: 1,
      expectedChunks: [
        """
        @_cdecl("Java_com_example_swift_SwiftModule__00024async__Lorg_swift_swiftkit_core_SwiftAsyncResultSink_2")
        public func Java_com_example_swift_SwiftModule__00024async__Lorg_swift_swiftkit_core_SwiftAsyncResultSink_2(environment: UnsafeMutablePointer<JNIEnv?>!, thisClass: jclass, result_sink: jobject?) {
          nonisolated(unsafe) let globalResultSink = environment.interface.NewGlobalRef(environment, result_sink)
          var task: Task<Void, Never>? = nil
          #if swift(>=6.2)
            if #available(macOS 26.0, iOS 26.0, watchOS 26.0, tvOS 26.0, *) {
              task = Task.immediate {
                var environment = try! JavaVirtualMachine.shared().environment()
                defer {
                  let deferEnvironment = try! JavaVirtualMachine.shared().environment()
                  deferEnvironment.interface.DeleteGlobalRef(deferEnvironment, globalResultSink)
                }
                do {
                  try await SwiftModule.async()
                  environment = try! JavaVirtualMachine.shared().environment()
                  if SwiftJavaRuntimeSupport.SwiftAsyncResultSink.isDone(globalResultSink, in: environment) { return }
                  SwiftJavaRuntimeSupport.SwiftAsyncResultSink.complete(globalResultSink, nil, in: environment)
                }
                catch {
                  let catchEnvironment = try! JavaVirtualMachine.shared().environment()
<<<<<<< HEAD
                  if SwiftJavaRuntimeSupport.SwiftAsyncResultSink.isDone(globalResultSink, in: catchEnvironment) { return }
                  let exception = catchEnvironment.makeJavaThrowable(for: error)
                  SwiftJavaRuntimeSupport.SwiftAsyncResultSink.fail(globalResultSink, exception, in: catchEnvironment)
=======
                  catchEnvironment.completeFutureExceptionally(error, future: globalFuture, method: _JNIMethodIDCache.CompletableFuture.completeExceptionally)
>>>>>>> main
                }
              }
            }
          #endif
          if task == nil {
            task = Task {
              var environment = try! JavaVirtualMachine.shared().environment()
              defer {
                let deferEnvironment = try! JavaVirtualMachine.shared().environment()
                deferEnvironment.interface.DeleteGlobalRef(deferEnvironment, globalResultSink)
              }
              do {
                try await SwiftModule.async()
                environment = try! JavaVirtualMachine.shared().environment()
                if SwiftJavaRuntimeSupport.SwiftAsyncResultSink.isDone(globalResultSink, in: environment) { return }
                SwiftJavaRuntimeSupport.SwiftAsyncResultSink.complete(globalResultSink, nil, in: environment)
              }
              catch {
                let catchEnvironment = try! JavaVirtualMachine.shared().environment()
<<<<<<< HEAD
                if SwiftJavaRuntimeSupport.SwiftAsyncResultSink.isDone(globalResultSink, in: catchEnvironment) { return }
                let exception = catchEnvironment.makeJavaThrowable(for: error)
                SwiftJavaRuntimeSupport.SwiftAsyncResultSink.fail(globalResultSink, exception, in: catchEnvironment)
=======
                catchEnvironment.completeFutureExceptionally(error, future: globalFuture, method: _JNIMethodIDCache.CompletableFuture.completeExceptionally)
>>>>>>> main
              }
            }
          }
          SwiftJavaRuntimeSupport.SwiftAsyncResultSink.bind(task!, to: result_sink, in: environment)
        }
        """
      ]
    )
  }

  /// Issue #915: a failed Java future is observed as `ExecutionException`.
  /// The thunk must hand that failure to `completeFutureExceptionally`, which
  /// keeps `getCause()` rather than completing with the wrapper.
  @Test("Async JNI failure preserves the Java exception cause (#915)")
  func asyncFailurePreservesJavaExceptionCause() throws {
    try assertOutput(
      input: "public func async() async throws",
      .jni,
      .swift,
      detectChunkByInitialLines: 2,
      expectedChunks: [
        """
        catch {
          let catchEnvironment = try! JavaVirtualMachine.shared().environment()
          catchEnvironment.completeFutureExceptionally(error, future: globalFuture, method: _JNIMethodIDCache.CompletableFuture.completeExceptionally)
        }
        """
      ]
    )
  }

  @Test("Import: (Int64) async -> Int64 (Java, CompletableFuture)")
  func completableFuture_asyncIntToInt_java() throws {
    try assertOutput(
      input: "public func async(i: Int64) async -> Int64",
      .jni,
      .java,
      detectChunkByInitialLines: 2,
      expectedChunks: [
        """
        /**
         * Downcall to Swift:
         * {@snippet lang=swift :
         * public func async(i: Int64) async -> Int64
         * }
         */
        public static java.util.concurrent.CompletableFuture<java.lang.Long> async(long i) {
          org.swift.swiftkit.core.SwiftAsyncResultSink<java.lang.Long, java.lang.Long> resultSink$ = org.swift.swiftkit.core.SwiftAsyncResultSink.create((futureResult$) -> {
            return futureResult$;
          }
          );
          SwiftModule.$async(i, resultSink$);
          return resultSink$.future();
        }
        """,
        """
        private static native void $async(long i, org.swift.swiftkit.core.SwiftAsyncResultSink<java.lang.Long, java.lang.Long> result_sink);
        """,
      ]
    )
  }

  @Test("Import: (Int64) async -> Int64 (Swift, CompletableFuture)")
  func completableFuture_asyncIntToInt_swift() throws {
    try assertOutput(
      input: "public func async(i: Int64) async -> Int64",
      .jni,
      .swift,
      detectChunkByInitialLines: 1,
      expectedChunks: [
        """
        @_cdecl("Java_com_example_swift_SwiftModule__00024async__JLorg_swift_swiftkit_core_SwiftAsyncResultSink_2")
        public func Java_com_example_swift_SwiftModule__00024async__JLorg_swift_swiftkit_core_SwiftAsyncResultSink_2(environment: UnsafeMutablePointer<JNIEnv?>!, thisClass: jclass, i: jlong, result_sink: jobject?) {
          nonisolated(unsafe) let globalResultSink = environment.interface.NewGlobalRef(environment, result_sink)
          var task: Task<Void, Never>? = nil
          #if swift(>=6.2)
          if #available(macOS 26.0, iOS 26.0, watchOS 26.0, tvOS 26.0, *) {
            task = Task.immediate {
              var environment = try! JavaVirtualMachine.shared().environment()
              defer {
                let deferEnvironment = try! JavaVirtualMachine.shared().environment()
                deferEnvironment.interface.DeleteGlobalRef(deferEnvironment, globalResultSink)
              }
              let swiftResult$ = await SwiftModule.async(i: Int64(fromJNI: i, in: environment))
              environment = try! JavaVirtualMachine.shared().environment()
              if SwiftJavaRuntimeSupport.SwiftAsyncResultSink.isDone(globalResultSink, in: environment) { return }
              let boxedResult$ = SwiftJavaRuntimeSupport._JNIBoxedConversions.box(swiftResult$.getJNILocalRefValue(in: environment), in: environment)
              SwiftJavaRuntimeSupport.SwiftAsyncResultSink.complete(globalResultSink, boxedResult$, in: environment)
            }
          }
          #endif // end of swift(>=6.2)
          if task == nil {
            task = Task {
              var environment = try! JavaVirtualMachine.shared().environment()
              defer {
                let deferEnvironment = try! JavaVirtualMachine.shared().environment()
                deferEnvironment.interface.DeleteGlobalRef(deferEnvironment, globalResultSink)
              }
              let swiftResult$ = await SwiftModule.async(i: Int64(fromJNI: i, in: environment))
              environment = try! JavaVirtualMachine.shared().environment()
              if SwiftJavaRuntimeSupport.SwiftAsyncResultSink.isDone(globalResultSink, in: environment) { return }
              let boxedResult$ = SwiftJavaRuntimeSupport._JNIBoxedConversions.box(swiftResult$.getJNILocalRefValue(in: environment), in: environment)
              SwiftJavaRuntimeSupport.SwiftAsyncResultSink.complete(globalResultSink, boxedResult$, in: environment)
            }
          }
          SwiftJavaRuntimeSupport.SwiftAsyncResultSink.bind(task!, to: result_sink, in: environment)
          return
        }
        """
      ]
    )
  }

  @Test("Import: (MyClass) async -> MyClass (Java, CompletableFuture)")
  func completableFuture_asyncMyClassToMyClass_java() throws {
    try assertOutput(
      input: """
        class MyClass { }

        public func async(c: MyClass) async -> MyClass
        """,
      .jni,
      .java,
      detectChunkByInitialLines: 2,
      expectedChunks: [
        """
        /**
         * Downcall to Swift:
         * {@snippet lang=swift :
         * public func async(c: MyClass) async -> MyClass
         * }
         */
        public static java.util.concurrent.CompletableFuture<MyClass> async(MyClass c, SwiftArena swiftArena) {
          org.swift.swiftkit.core.SwiftAsyncResultSink<java.lang.Long, MyClass> resultSink$ = org.swift.swiftkit.core.SwiftAsyncResultSink.create(swiftArena, (futureResult$, resultArena$) -> {
            return MyClass.wrapMemoryAddressUnsafe(futureResult$, resultArena$);
          }
          );
          SwiftModule.$async(c.$memoryAddress(), resultSink$);
          return resultSink$.future();
        }
        """,
        """
        private static native void $async(long c, org.swift.swiftkit.core.SwiftAsyncResultSink<java.lang.Long, MyClass> result_sink);
        """,
      ]
    )
  }

  @Test("Import: (MyClass) async -> MyClass (Swift, CompletableFuture)")
  func completableFuture_asyncMyClassToMyClass_swift() throws {
    try assertOutput(
      input: """
        class MyClass { }

        public func async(c: MyClass) async -> MyClass
        """,
      .jni,
      .swift,
      detectChunkByInitialLines: 1,
      expectedChunks: [
        """
        @_cdecl("Java_com_example_swift_SwiftModule__00024async__JLorg_swift_swiftkit_core_SwiftAsyncResultSink_2")
        public func Java_com_example_swift_SwiftModule__00024async__JLorg_swift_swiftkit_core_SwiftAsyncResultSink_2(environment: UnsafeMutablePointer<JNIEnv?>!, thisClass: jclass, c: jlong, result_sink: jobject?) {
          assert(c != 0, "c memory address was null")
          let cBits$ = Int(Int64(fromJNI: c, in: environment))
          let c$ = UnsafeMutablePointer<MyClass>(bitPattern: cBits$)
          guard let c$ else {
            fatalError("c memory address was null in call to \\(#function)!")
          }
          nonisolated(unsafe) let globalResultSink = environment.interface.NewGlobalRef(environment, result_sink)
          var task: Task<Void, Never>? = nil
          #if swift(>=6.2)
            if #available(macOS 26.0, iOS 26.0, watchOS 26.0, tvOS 26.0, *) {
              task = Task.immediate {
                var environment = try! JavaVirtualMachine.shared().environment()
                defer {
                  let deferEnvironment = try! JavaVirtualMachine.shared().environment()
                  deferEnvironment.interface.DeleteGlobalRef(deferEnvironment, globalResultSink)
                }
                let swiftResult$ = await SwiftModule.async(c: c$.pointee)
                environment = try! JavaVirtualMachine.shared().environment()
                if SwiftJavaRuntimeSupport.SwiftAsyncResultSink.isDone(globalResultSink, in: environment) { return }
                let result$ = UnsafeMutablePointer<MyClass>.allocate(capacity: 1)
                result$.initialize(to: swiftResult$)
                let resultBits$ = Int64(Int(bitPattern: result$))
                let boxedResult$ = SwiftJavaRuntimeSupport._JNIBoxedConversions.box(resultBits$.getJNILocalRefValue(in: environment), in: environment)
                SwiftJavaRuntimeSupport.SwiftAsyncResultSink.complete(globalResultSink, boxedResult$, in: environment)
              }
            }
          #endif
          if task == nil {
            task = Task {
              var environment = try! JavaVirtualMachine.shared().environment()
              defer {
                let deferEnvironment = try! JavaVirtualMachine.shared().environment()
                deferEnvironment.interface.DeleteGlobalRef(deferEnvironment, globalResultSink)
              }
              let swiftResult$ = await SwiftModule.async(c: c$.pointee)
              environment = try! JavaVirtualMachine.shared().environment()
              if SwiftJavaRuntimeSupport.SwiftAsyncResultSink.isDone(globalResultSink, in: environment) { return }
              let result$ = UnsafeMutablePointer<MyClass>.allocate(capacity: 1)
              result$.initialize(to: swiftResult$)
              let resultBits$ = Int64(Int(bitPattern: result$))
              let boxedResult$ = SwiftJavaRuntimeSupport._JNIBoxedConversions.box(resultBits$.getJNILocalRefValue(in: environment), in: environment)
              SwiftJavaRuntimeSupport.SwiftAsyncResultSink.complete(globalResultSink, boxedResult$, in: environment)
            }
          }
          SwiftJavaRuntimeSupport.SwiftAsyncResultSink.bind(task!, to: result_sink, in: environment)
          return
        }
        """
      ]
    )
  }

  @Test("Import: (String) async -> String (Java, CompletableFuture)")
  func completableFuture_asyncStringToString_java() throws {
    try assertOutput(
      input: """
        public func async(s: String) async -> String
        """,
      .jni,
      .java,
      detectChunkByInitialLines: 2,
      expectedChunks: [
        """
        public static java.util.concurrent.CompletableFuture<java.lang.String> async(java.lang.String s) {
          org.swift.swiftkit.core.SwiftAsyncResultSink<java.lang.String, java.lang.String> resultSink$ = org.swift.swiftkit.core.SwiftAsyncResultSink.create((futureResult$) -> {
            return futureResult$;
          }
          );
          SwiftModule.$async(s, resultSink$);
          return resultSink$.future();
        }
        """,
        """
        private static native void $async(java.lang.String s, org.swift.swiftkit.core.SwiftAsyncResultSink<java.lang.String, java.lang.String> result_sink);
        """,
      ]
    )
  }

  @Test("Import: (String) async -> String (Swift, CompletableFuture)")
  func completableFuture_asyncStringToString_swift() throws {
    try assertOutput(
      input: """
        public func async(s: String) async -> String
        """,
      .jni,
      .swift,
      detectChunkByInitialLines: 1,
      expectedChunks: [
        """
        @_cdecl("Java_com_example_swift_SwiftModule__00024async__Ljava_lang_String_2Lorg_swift_swiftkit_core_SwiftAsyncResultSink_2")
        public func Java_com_example_swift_SwiftModule__00024async__Ljava_lang_String_2Lorg_swift_swiftkit_core_SwiftAsyncResultSink_2(environment: UnsafeMutablePointer<JNIEnv?>!, thisClass: jclass, s: jstring?, result_sink: jobject?) {
          nonisolated(unsafe) let s = environment.interface.NewGlobalRef(environment, s)
          nonisolated(unsafe) let globalResultSink = environment.interface.NewGlobalRef(environment, result_sink)
          ...
          defer {
            let deferEnvironment = try! JavaVirtualMachine.shared().environment()
            deferEnvironment.interface.DeleteGlobalRef(deferEnvironment, globalResultSink)
            deferEnvironment.interface.DeleteGlobalRef(deferEnvironment, s)
          }
          ...
          SwiftJavaRuntimeSupport.SwiftAsyncResultSink.complete(globalResultSink, swiftResult$.getJNILocalRefValue(in: environment), in: environment)
          ...
        }
        """
      ]
    )
  }

  @Test("Import: (MyClass) async -> MyClass (Java, LegacyFuture)")
  func legacyFuture_asyncMyClassToMyClass_java() throws {
    var config = Configuration()
    config.asyncFuncMode = .legacyFuture

    try assertOutput(
      input: """
        class MyClass { }

        public func async(c: MyClass) async -> MyClass
        """,
      config: config,
      .jni,
      .java,
      detectChunkByInitialLines: 1,
      expectedChunks: [
        """
        public static java.util.concurrent.Future<MyClass> async(MyClass c, SwiftArena swiftArena) {
          org.swift.swiftkit.core.SimpleCompletableFuture<java.lang.Long> future$ = new org.swift.swiftkit.core.SimpleCompletableFuture<java.lang.Long>();
          SwiftModule.$async(c.$memoryAddress(), future$);
          return future$.thenApply((futureResult$) -> {
            return MyClass.wrapMemoryAddressUnsafe(futureResult$, swiftArena);
          }
          );
        }
        """,
        """
        private static native void $async(long c, org.swift.swiftkit.core.SimpleCompletableFuture<java.lang.Long> result_future);
        """,
      ]
    )
  }

  @Test("Import: (MyClass) async -> MyClass (Swift, LegacyFuture)")
  func legacyFuture_asyncMyClassToMyClass_swift() throws {
    var config = Configuration()
    config.asyncFuncMode = .legacyFuture

    try assertOutput(
      input: """
        class MyClass { }

        public func async(c: MyClass) async -> MyClass
        """,
      config: config,
      .jni,
      .swift,
      detectChunkByInitialLines: 1,
      expectedChunks: [
        """
        @_cdecl("Java_com_example_swift_SwiftModule__00024async__JLorg_swift_swiftkit_core_SimpleCompletableFuture_2")
        public func Java_com_example_swift_SwiftModule__00024async__JLorg_swift_swiftkit_core_SimpleCompletableFuture_2(environment: UnsafeMutablePointer<JNIEnv?>!, thisClass: jclass, c: jlong, result_future: jobject?) {
          ...
          var task: Task<Void, Never>? = nil
          ...
          _ = environment.interface.CallBooleanMethodA(environment, globalFuture, _JNIMethodIDCache.SimpleCompletableFuture.complete, [jvalue(l: boxedResult$)])
          ...
        }
        """
      ]
    )
  }

  @Test(
    "Import: async with result in out parameters completes future with nil (Swift, CompletableFuture)",
    arguments: [
      (
        """
        public struct MyID<T> {
          public var rawValue: T
        }
        public func asyncGeneric() async -> MyID<String>
        """,
        "asyncGeneric"
      ),
      (
        """
        public protocol Shape {
          func area() -> Double
        }
        public func asyncExistential() async -> any Shape
        """,
        "asyncExistential"
      ),
      (
        "public func asyncTuple() async -> (Int64, String)",
        "asyncTuple"
      ),
    ]
  )
  func completableFuture_asyncOutParameterResult_swift(input: String, functionName: String) throws {
    try assertOutput(
      input: input,
      .jni,
      .swift,
      detectChunkByInitialLines: 1,
      expectedChunks: [
        """
        let swiftResult$ = await SwiftModule.\(functionName)()
        environment = try! JavaVirtualMachine.shared().environment()
        if SwiftJavaRuntimeSupport.SwiftAsyncResultSink.isDone(globalResultSink, in: environment) { return }
        ...
        SwiftJavaRuntimeSupport.SwiftAsyncResultSink.complete(globalResultSink, nil, in: environment)
        """
      ],
      notExpectedChunks: [
        "[jvalue(l: )]"
      ]
    )
  }
}
