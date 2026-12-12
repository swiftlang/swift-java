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
import Testing

@Suite
struct JNIThrowingClosureTests {

  @Test
  func throwingClosure_javaBindings() throws {
    let source =
      """
      public func throwingClosure(closure: (Int64) throws -> Int64) throws -> Int64 {}
      """

    try assertOutput(
      input: source,
      .jni,
      .java,
      detectChunkByInitialLines: 1,
      expectedChunks: [
        """
        public static class throwingClosure {
          /** Corresponds to the Swift closure parameter of type {@code (Int64) throws -> Int64}. */
          @FunctionalInterface
          public interface closure {
            long apply(long _0) throws Exception;

            default long invoke(long _0) throws Exception {
              return apply(_0);
            }
          }
        }
        """,
        """
        public static long throwingClosure(com.example.swift.SwiftModule.throwingClosure.closure closure) throws Exception {
        """,
      ],
      notExpectedChunks: [
        // A matching `java.util.function` interface can't throw checked exceptions.
        "java.util.function.LongUnaryOperator"
      ]
    )
  }

  @Test
  func throwingClosure_swiftThunks() throws {
    let source =
      """
      public func throwingClosure(closure: (Int64) throws -> Int64) throws -> Int64 {}
      """

    try assertOutput(
      input: source,
      .jni,
      .swift,
      detectChunkByInitialLines: 1,
      expectedChunks: [
        """
        let methodID$ = environment.swiftInterface.GetMethodID(environment, class$, "apply", "(J)J")!
        environment.swiftInterface.DeleteLocalRef(environment, class$)
        let arguments$: [JNITypes.jvalue] = [_0.getJValue(in: environment)]
        let upcallResult$ = environment.swiftInterface.CallLongMethodA(environment, closure, methodID$, arguments$)
        try environment.rethrowPendingJavaException()
        return Int64(fromJNI: upcallResult$, in: environment)
        }
        """
      ]
    )
  }

  @Test
  func throwingVoidClosure_swiftThunks() throws {
    let source =
      """
      public func throwingVoidClosure(closure: () throws -> Void) throws {}
      """

    try assertOutput(
      input: source,
      .jni,
      .swift,
      detectChunkByInitialLines: 1,
      expectedChunks: [
        """
        let methodID$ = environment.swiftInterface.GetMethodID(environment, class$, "apply", "()V")!
        environment.swiftInterface.DeleteLocalRef(environment, class$)
        let arguments$: [JNITypes.jvalue] = []
        environment.swiftInterface.CallVoidMethodA(environment, closure, methodID$, arguments$)
        try environment.rethrowPendingJavaException()
        }
        """
      ],
      notExpectedChunks: [
        // A non-throwing `() -> Void` closure maps to `Runnable.run`.
        "\"run\""
      ]
    )
  }

  @Test
  func throwingClosure_nonThrowingFunction_javaBindings() throws {
    let source =
      """
      public func handled(closure: () throws -> Int64) -> Int64 {}
      """

    try assertOutput(
      input: source,
      .jni,
      .java,
      detectChunkByInitialLines: 1,
      expectedChunks: [
        """
        long apply() throws Exception;
        """,
        """
        public static long handled(com.example.swift.SwiftModule.handled.closure closure) {
        """,
      ]
    )
  }

  @Test
  func throwingEscapingClosure_swiftThunks() throws {
    let source =
      """
      public func setCallback(callback: @escaping () throws -> Int64) {}
      """

    try assertOutput(
      input: source,
      .jni,
      .swift,
      detectChunkByInitialLines: 1,
      expectedChunks: [
        """
        @JavaInterface("com.example.swift.SwiftModule$setCallback$callback")
        public struct JavaSwiftModule_setCallback_callback {
          @JavaMethod
          public func apply() throws -> Int64
        }
        """,
        """
        return try javaInterface_callback$.apply()
        """,
      ]
    )
  }

  @Test
  func throwingEscapingClosure_javaBindings() throws {
    let source =
      """
      public func setCallback(callback: @escaping () throws -> Int64) {}
      """

    try assertOutput(
      input: source,
      .jni,
      .java,
      detectChunkByInitialLines: 1,
      expectedChunks: [
        """
        public interface callback {
          long apply() throws Exception;

          default long invoke() throws Exception {
            return apply();
          }
        }
        """
      ]
    )
  }

  @Test
  func typedThrowingClosure_isNotExported() throws {
    let source =
      """
      public struct MyError: Error {}
      public func typedThrowingClosure(closure: () throws(MyError) -> Void) {}
      """

    try assertOutput(
      input: source,
      .jni,
      .java,
      expectedChunks: [],
      notExpectedChunks: [
        "typedThrowingClosure("
      ]
    )
  }
}
