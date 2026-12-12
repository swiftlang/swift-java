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
import Testing

@Suite
struct JNIClosureTests {
  let source =
    """
    public func emptyClosure(closure: () -> ()) {}
    public func closureBoolSupplier(closure: () -> Bool) {}
    public func closureIntSupplier(closure: () -> Int32) {}
    public func closureLongSupplier(closure: () -> Int64) {}
    public func closureDoubleSupplier(closure: () -> Double) {}

    public func closureIntConsumer(closure: (Int32) -> Void) {}
    public func closureLongConsumer(closure: (Int64) -> Void) {}
    public func closureDoubleConsumer(closure: (Double) -> Void) {}

    public func closureIntPredicate(closure: (Int32) -> Bool) {}
    public func closureLongPredicate(closure: (Int64) -> Bool) {}
    public func closureDoublePredicate(closure: (Double) -> Bool) {}

    public func closureIntUnaryOperator(closure: (Int32) -> Int32) {}
    public func closureLongUnaryOperator(closure: (Int64) -> Int64) {}
    public func closureDoubleUnaryOperator(closure: (Double) -> Double) {}

    public func closureDoubleToIntFunction(closure: (Double) -> Int32) {}
    public func closureLongToIntFunction(closure: (Int64) -> Int32) {}

    public func closureDoubleToLongFunction(closure: (Double) -> Int64) {}
    public func closureIntToLongFunction(closure: (Int32) -> Int64) {}

    public func closureIntToDoubleFunction(closure: (Int32) -> Double) {}
    public func closureLongToDoubleFunction(closure: (Int64) -> Double) {}

    public func closureIntBinaryOperator(closure: (Int32, Int32) -> Int32) {}
    public func closureLongBinaryOperator(closure: (Int64, Int64) -> Int64) {}
    public func closureDoubleBinaryOperator(closure: (Double, Double) -> Double) {}

    public func closureWithArgumentsAndReturn(closure: (Int64, Bool) -> Int64) {}
    """

  @Test
  func emptyClosure_javaBindings() throws {
    try assertOutput(
      input: source,
      .jni,
      .java,
      expectedChunks: [
        """
        /**
         * Downcall to Swift:
         * {@snippet lang=swift :
         * public func emptyClosure(closure: () -> ())
         * }
         */
        public static void emptyClosure(java.lang.Runnable closure) {
          SwiftModule.$emptyClosure(closure);
        }
        """,
        """
        private static native void $emptyClosure(java.lang.Runnable closure);
        """,
      ]
    )
  }

  @Test
  func closureBoolSupplier_javaBindings() throws {
    try assertOutput(
      input: source,
      .jni,
      .java,
      expectedChunks: [
        """
        /**
         * Downcall to Swift:
         * {@snippet lang=swift :
         * public func closureBoolSupplier(closure: () -> Bool)
         * }
         */
        public static void closureBoolSupplier(java.util.function.BooleanSupplier closure) {
          SwiftModule.$closureBoolSupplier(closure);
        }
        """,
        """
        private static native void $closureBoolSupplier(java.util.function.BooleanSupplier closure);
        """,
      ]
    )
  }

  @Test
  func closureIntSupplier_javaBindings() throws {
    try assertOutput(
      input: source,
      .jni,
      .java,
      expectedChunks: [
        """
        /**
         * Downcall to Swift:
         * {@snippet lang=swift :
         * public func closureIntSupplier(closure: () -> Int32)
         * }
         */
        public static void closureIntSupplier(java.util.function.IntSupplier closure) {
          SwiftModule.$closureIntSupplier(closure);
        }
        """,
        """
        private static native void $closureIntSupplier(java.util.function.IntSupplier closure);
        """,
      ]
    )
  }

  @Test
  func closureLongSupplier_javaBindings() throws {
    try assertOutput(
      input: source,
      .jni,
      .java,
      expectedChunks: [
        """
        /**
         * Downcall to Swift:
         * {@snippet lang=swift :
         * public func closureLongSupplier(closure: () -> Int64)
         * }
         */
        public static void closureLongSupplier(java.util.function.LongSupplier closure) {
          SwiftModule.$closureLongSupplier(closure);
        }
        """,
        """
        private static native void $closureLongSupplier(java.util.function.LongSupplier closure);
        """,
      ]
    )
  }

  @Test
  func closureDoubleSupplier_javaBindings() throws {
    try assertOutput(
      input: source,
      .jni,
      .java,
      expectedChunks: [
        """
        /**
         * Downcall to Swift:
         * {@snippet lang=swift :
         * public func closureDoubleSupplier(closure: () -> Double)
         * }
         */
        public static void closureDoubleSupplier(java.util.function.DoubleSupplier closure) {
          SwiftModule.$closureDoubleSupplier(closure);
        }
        """,
        """
        private static native void $closureDoubleSupplier(java.util.function.DoubleSupplier closure);
        """,
      ]
    )
  }

  @Test
  func closureIntConsumer_javaBindings() throws {
    try assertOutput(
      input: source,
      .jni,
      .java,
      expectedChunks: [
        """
        /**
         * Downcall to Swift:
         * {@snippet lang=swift :
         * public func closureIntConsumer(closure: (Int32) -> Void)
         * }
         */
        public static void closureIntConsumer(java.util.function.IntConsumer closure) {
          SwiftModule.$closureIntConsumer(closure);
        }
        """,
        """
        private static native void $closureIntConsumer(java.util.function.IntConsumer closure);
        """,
      ]
    )
  }

  @Test
  func closureLongConsumer_javaBindings() throws {
    try assertOutput(
      input: source,
      .jni,
      .java,
      expectedChunks: [
        """
        /**
         * Downcall to Swift:
         * {@snippet lang=swift :
         * public func closureLongConsumer(closure: (Int64) -> Void)
         * }
         */
        public static void closureLongConsumer(java.util.function.LongConsumer closure) {
          SwiftModule.$closureLongConsumer(closure);
        }
        """,
        """
        private static native void $closureLongConsumer(java.util.function.LongConsumer closure);
        """,
      ]
    )
  }

  @Test
  func closureDoubleConsumer_javaBindings() throws {
    try assertOutput(
      input: source,
      .jni,
      .java,
      expectedChunks: [
        """
        /**
         * Downcall to Swift:
         * {@snippet lang=swift :
         * public func closureDoubleConsumer(closure: (Double) -> Void)
         * }
         */
        public static void closureDoubleConsumer(java.util.function.DoubleConsumer closure) {
          SwiftModule.$closureDoubleConsumer(closure);
        }
        """,
        """
        private static native void $closureDoubleConsumer(java.util.function.DoubleConsumer closure);
        """,
      ]
    )
  }

  @Test
  func closureIntPredicate_javaBindings() throws {
    try assertOutput(
      input: source,
      .jni,
      .java,
      expectedChunks: [
        """
        /**
         * Downcall to Swift:
         * {@snippet lang=swift :
         * public func closureIntPredicate(closure: (Int32) -> Bool)
         * }
         */
        public static void closureIntPredicate(java.util.function.IntPredicate closure) {
          SwiftModule.$closureIntPredicate(closure);
        }
        """,
        """
        private static native void $closureIntPredicate(java.util.function.IntPredicate closure);
        """,
      ]
    )
  }

  @Test
  func closureLongPredicate_javaBindings() throws {
    try assertOutput(
      input: source,
      .jni,
      .java,
      expectedChunks: [
        """
        /**
         * Downcall to Swift:
         * {@snippet lang=swift :
         * public func closureLongPredicate(closure: (Int64) -> Bool)
         * }
         */
        public static void closureLongPredicate(java.util.function.LongPredicate closure) {
          SwiftModule.$closureLongPredicate(closure);
        }
        """,
        """
        private static native void $closureLongPredicate(java.util.function.LongPredicate closure);
        """,
      ]
    )
  }

  @Test
  func closureDoublePredicate_javaBindings() throws {
    try assertOutput(
      input: source,
      .jni,
      .java,
      expectedChunks: [
        """
        /**
         * Downcall to Swift:
         * {@snippet lang=swift :
         * public func closureDoublePredicate(closure: (Double) -> Bool)
         * }
         */
        public static void closureDoublePredicate(java.util.function.DoublePredicate closure) {
          SwiftModule.$closureDoublePredicate(closure);
        }
        """,
        """
        private static native void $closureDoublePredicate(java.util.function.DoublePredicate closure);
        """,
      ]
    )
  }

  @Test
  func closureIntUnaryOperator_javaBindings() throws {
    try assertOutput(
      input: source,
      .jni,
      .java,
      expectedChunks: [
        """
        /**
         * Downcall to Swift:
         * {@snippet lang=swift :
         * public func closureIntUnaryOperator(closure: (Int32) -> Int32)
         * }
         */
        public static void closureIntUnaryOperator(java.util.function.IntUnaryOperator closure) {
          SwiftModule.$closureIntUnaryOperator(closure);
        }
        """,
        """
        private static native void $closureIntUnaryOperator(java.util.function.IntUnaryOperator closure);
        """,
      ]
    )
  }

  @Test
  func closureLongUnaryOperator_javaBindings() throws {
    try assertOutput(
      input: source,
      .jni,
      .java,
      expectedChunks: [
        """
        /**
         * Downcall to Swift:
         * {@snippet lang=swift :
         * public func closureLongUnaryOperator(closure: (Int64) -> Int64)
         * }
         */
        public static void closureLongUnaryOperator(java.util.function.LongUnaryOperator closure) {
          SwiftModule.$closureLongUnaryOperator(closure);
        }
        """,
        """
        private static native void $closureLongUnaryOperator(java.util.function.LongUnaryOperator closure);
        """,
      ]
    )
  }

  @Test
  func closureDoubleUnaryOperator_javaBindings() throws {
    try assertOutput(
      input: source,
      .jni,
      .java,
      expectedChunks: [
        """
        /**
         * Downcall to Swift:
         * {@snippet lang=swift :
         * public func closureDoubleUnaryOperator(closure: (Double) -> Double)
         * }
         */
        public static void closureDoubleUnaryOperator(java.util.function.DoubleUnaryOperator closure) {
          SwiftModule.$closureDoubleUnaryOperator(closure);
        }
        """,
        """
        private static native void $closureDoubleUnaryOperator(java.util.function.DoubleUnaryOperator closure);
        """,
      ]
    )
  }

  @Test
  func closureDoubleToIntFunction_javaBindings() throws {
    try assertOutput(
      input: source,
      .jni,
      .java,
      expectedChunks: [
        """
        /**
         * Downcall to Swift:
         * {@snippet lang=swift :
         * public func closureDoubleToIntFunction(closure: (Double) -> Int32)
         * }
         */
        public static void closureDoubleToIntFunction(java.util.function.DoubleToIntFunction closure) {
          SwiftModule.$closureDoubleToIntFunction(closure);
        }
        """,
        """
        private static native void $closureDoubleToIntFunction(java.util.function.DoubleToIntFunction closure);
        """,
      ]
    )
  }

  @Test
  func closureLongToIntFunction_javaBindings() throws {
    try assertOutput(
      input: source,
      .jni,
      .java,
      expectedChunks: [
        """
        /**
         * Downcall to Swift:
         * {@snippet lang=swift :
         * public func closureLongToIntFunction(closure: (Int64) -> Int32)
         * }
         */
        public static void closureLongToIntFunction(java.util.function.LongToIntFunction closure) {
          SwiftModule.$closureLongToIntFunction(closure);
        }
        """,
        """
        private static native void $closureLongToIntFunction(java.util.function.LongToIntFunction closure);
        """,
      ]
    )
  }

  @Test
  func closureDoubleToLongFunction_javaBindings() throws {
    try assertOutput(
      input: source,
      .jni,
      .java,
      expectedChunks: [
        """
        /**
         * Downcall to Swift:
         * {@snippet lang=swift :
         * public func closureDoubleToLongFunction(closure: (Double) -> Int64)
         * }
         */
        public static void closureDoubleToLongFunction(java.util.function.DoubleToLongFunction closure) {
          SwiftModule.$closureDoubleToLongFunction(closure);
        }
        """,
        """
        private static native void $closureDoubleToLongFunction(java.util.function.DoubleToLongFunction closure);
        """,
      ]
    )
  }

  @Test
  func closureIntToLongFunction_javaBindings() throws {
    try assertOutput(
      input: source,
      .jni,
      .java,
      expectedChunks: [
        """
        /**
         * Downcall to Swift:
         * {@snippet lang=swift :
         * public func closureIntToLongFunction(closure: (Int32) -> Int64)
         * }
         */
        public static void closureIntToLongFunction(java.util.function.IntToLongFunction closure) {
          SwiftModule.$closureIntToLongFunction(closure);
        }
        """,
        """
        private static native void $closureIntToLongFunction(java.util.function.IntToLongFunction closure);
        """,
      ]
    )
  }

  @Test
  func closureIntToDoubleFunction_javaBindings() throws {
    try assertOutput(
      input: source,
      .jni,
      .java,
      expectedChunks: [
        """
        /**
         * Downcall to Swift:
         * {@snippet lang=swift :
         * public func closureIntToDoubleFunction(closure: (Int32) -> Double)
         * }
         */
        public static void closureIntToDoubleFunction(java.util.function.IntToDoubleFunction closure) {
          SwiftModule.$closureIntToDoubleFunction(closure);
        }
        """,
        """
        private static native void $closureIntToDoubleFunction(java.util.function.IntToDoubleFunction closure);
        """,
      ]
    )
  }

  @Test
  func closureLongToDoubleFunction_javaBindings() throws {
    try assertOutput(
      input: source,
      .jni,
      .java,
      expectedChunks: [
        """
        /**
         * Downcall to Swift:
         * {@snippet lang=swift :
         * public func closureLongToDoubleFunction(closure: (Int64) -> Double)
         * }
         */
        public static void closureLongToDoubleFunction(java.util.function.LongToDoubleFunction closure) {
          SwiftModule.$closureLongToDoubleFunction(closure);
        }
        """,
        """
        private static native void $closureLongToDoubleFunction(java.util.function.LongToDoubleFunction closure);
        """,
      ]
    )
  }

  @Test
  func closureIntBinaryOperator_javaBindings() throws {
    try assertOutput(
      input: source,
      .jni,
      .java,
      expectedChunks: [
        """
        /**
         * Downcall to Swift:
         * {@snippet lang=swift :
         * public func closureIntBinaryOperator(closure: (Int32, Int32) -> Int32)
         * }
         */
        public static void closureIntBinaryOperator(java.util.function.IntBinaryOperator closure) {
          SwiftModule.$closureIntBinaryOperator(closure);
        }
        """,
        """
        private static native void $closureIntBinaryOperator(java.util.function.IntBinaryOperator closure);
        """,
      ]
    )
  }

  @Test
  func closureLongBinaryOperator_javaBindings() throws {
    try assertOutput(
      input: source,
      .jni,
      .java,
      expectedChunks: [
        """
        /**
         * Downcall to Swift:
         * {@snippet lang=swift :
         * public func closureLongBinaryOperator(closure: (Int64, Int64) -> Int64)
         * }
         */
        public static void closureLongBinaryOperator(java.util.function.LongBinaryOperator closure) {
          SwiftModule.$closureLongBinaryOperator(closure);
        }
        """,
        """
        private static native void $closureLongBinaryOperator(java.util.function.LongBinaryOperator closure);
        """,
      ]
    )
  }

  @Test
  func closureDoubleBinaryOperator_javaBindings() throws {
    try assertOutput(
      input: source,
      .jni,
      .java,
      expectedChunks: [
        """
        /**
         * Downcall to Swift:
         * {@snippet lang=swift :
         * public func closureDoubleBinaryOperator(closure: (Double, Double) -> Double)
         * }
         */
        public static void closureDoubleBinaryOperator(java.util.function.DoubleBinaryOperator closure) {
          SwiftModule.$closureDoubleBinaryOperator(closure);
        }
        """,
        """
        private static native void $closureDoubleBinaryOperator(java.util.function.DoubleBinaryOperator closure);
        """,
      ]
    )
  }

  @Test
  func emptyClosure_swiftThunks() throws {
    try assertOutput(
      input: source,
      .jni,
      .swift,
      detectChunkByInitialLines: 1,
      expectedChunks: [
        """
        @_cdecl("Java_com_example_swift_SwiftModule__00024emptyClosure__Ljava_lang_Runnable_2")
        public func Java_com_example_swift_SwiftModule__00024emptyClosure__Ljava_lang_Runnable_2(environment: JNIEnvironment!, thisClass: JNITypes.jclass, closure: JNITypes.jobject?) {
          SwiftModule.emptyClosure(closure: {
            let class$ = environment.swiftInterface.GetObjectClass(environment, closure)
            let methodID$ = environment.swiftInterface.GetMethodID(environment, class$, "run", "()V")!
            environment.swiftInterface.DeleteLocalRef(environment, class$)
            let arguments$: [JNITypes.jvalue] = []
            environment.swiftInterface.CallVoidMethodA(environment, closure, methodID$, arguments$)
          }
          )
        }
        """
      ]
    )
  }

  @Test
  func closureBoolSupplier_swiftThunks() throws {
    try assertOutput(
      input: source,
      .jni,
      .swift,
      detectChunkByInitialLines: 1,
      expectedChunks: [
        """
        @_cdecl("Java_com_example_swift_SwiftModule__00024closureBoolSupplier__Ljava_util_function_BooleanSupplier_2")
        public func Java_com_example_swift_SwiftModule__00024closureBoolSupplier__Ljava_util_function_BooleanSupplier_2(environment: JNIEnvironment!, thisClass: JNITypes.jclass, closure: JNITypes.jobject?) {
          SwiftModule.closureBoolSupplier(closure: {
            let class$ = environment.swiftInterface.GetObjectClass(environment, closure)
            let methodID$ = environment.swiftInterface.GetMethodID(environment, class$, "getAsBoolean", "()Z")!
            environment.swiftInterface.DeleteLocalRef(environment, class$)
            let arguments$: [JNITypes.jvalue] = []
            return Bool(fromJNI: environment.swiftInterface.CallBooleanMethodA(environment, closure, methodID$, arguments$), in: environment)
          }
          )
        }
        """
      ]
    )
  }

  @Test
  func closureIntSupplier_swiftThunks() throws {
    try assertOutput(
      input: source,
      .jni,
      .swift,
      detectChunkByInitialLines: 1,
      expectedChunks: [
        """
        @_cdecl("Java_com_example_swift_SwiftModule__00024closureIntSupplier__Ljava_util_function_IntSupplier_2")
        public func Java_com_example_swift_SwiftModule__00024closureIntSupplier__Ljava_util_function_IntSupplier_2(environment: JNIEnvironment!, thisClass: JNITypes.jclass, closure: JNITypes.jobject?) {
          SwiftModule.closureIntSupplier(closure: {
            let class$ = environment.swiftInterface.GetObjectClass(environment, closure)
            let methodID$ = environment.swiftInterface.GetMethodID(environment, class$, "getAsInt", "()I")!
            environment.swiftInterface.DeleteLocalRef(environment, class$)
            let arguments$: [JNITypes.jvalue] = []
            return Int32(fromJNI: environment.swiftInterface.CallIntMethodA(environment, closure, methodID$, arguments$), in: environment)
          }
          )
        }
        """
      ]
    )
  }

  @Test
  func closureLongSupplier_swiftThunks() throws {
    try assertOutput(
      input: source,
      .jni,
      .swift,
      detectChunkByInitialLines: 1,
      expectedChunks: [
        """
        @_cdecl("Java_com_example_swift_SwiftModule__00024closureLongSupplier__Ljava_util_function_LongSupplier_2")
        public func Java_com_example_swift_SwiftModule__00024closureLongSupplier__Ljava_util_function_LongSupplier_2(environment: JNIEnvironment!, thisClass: JNITypes.jclass, closure: JNITypes.jobject?) {
          SwiftModule.closureLongSupplier(closure: {
            let class$ = environment.swiftInterface.GetObjectClass(environment, closure)
            let methodID$ = environment.swiftInterface.GetMethodID(environment, class$, "getAsLong", "()J")!
            environment.swiftInterface.DeleteLocalRef(environment, class$)
            let arguments$: [JNITypes.jvalue] = []
            return Int64(fromJNI: environment.swiftInterface.CallLongMethodA(environment, closure, methodID$, arguments$), in: environment)
          }
          )
        }
        """
      ]
    )
  }

  @Test
  func closureDoubleSupplier_swiftThunks() throws {
    try assertOutput(
      input: source,
      .jni,
      .swift,
      detectChunkByInitialLines: 1,
      expectedChunks: [
        """
        @_cdecl("Java_com_example_swift_SwiftModule__00024closureDoubleSupplier__Ljava_util_function_DoubleSupplier_2")
        public func Java_com_example_swift_SwiftModule__00024closureDoubleSupplier__Ljava_util_function_DoubleSupplier_2(environment: JNIEnvironment!, thisClass: JNITypes.jclass, closure: JNITypes.jobject?) {
          SwiftModule.closureDoubleSupplier(closure: {
            let class$ = environment.swiftInterface.GetObjectClass(environment, closure)
            let methodID$ = environment.swiftInterface.GetMethodID(environment, class$, "getAsDouble", "()D")!
            environment.swiftInterface.DeleteLocalRef(environment, class$)
            let arguments$: [JNITypes.jvalue] = []
            return Double(fromJNI: environment.swiftInterface.CallDoubleMethodA(environment, closure, methodID$, arguments$), in: environment)
          }
          )
        }
        """
      ]
    )
  }

  @Test
  func closureIntConsumer_swiftThunks() throws {
    try assertOutput(
      input: source,
      .jni,
      .swift,
      detectChunkByInitialLines: 1,
      expectedChunks: [
        """
        @_cdecl("Java_com_example_swift_SwiftModule__00024closureIntConsumer__Ljava_util_function_IntConsumer_2")
        public func Java_com_example_swift_SwiftModule__00024closureIntConsumer__Ljava_util_function_IntConsumer_2(environment: JNIEnvironment!, thisClass: JNITypes.jclass, closure: JNITypes.jobject?) {
          SwiftModule.closureIntConsumer(closure: {
            let class$ = environment.swiftInterface.GetObjectClass(environment, closure)
            let methodID$ = environment.swiftInterface.GetMethodID(environment, class$, "accept", "(I)V")!
            environment.swiftInterface.DeleteLocalRef(environment, class$)
            let arguments$: [JNITypes.jvalue] = [_0.getJValue(in: environment)]
            environment.swiftInterface.CallVoidMethodA(environment, closure, methodID$, arguments$)
          }
          )
        }
        """
      ]
    )
  }

  @Test
  func closureLongConsumer_swiftThunks() throws {
    try assertOutput(
      input: source,
      .jni,
      .swift,
      detectChunkByInitialLines: 1,
      expectedChunks: [
        """
        @_cdecl("Java_com_example_swift_SwiftModule__00024closureLongConsumer__Ljava_util_function_LongConsumer_2")
        public func Java_com_example_swift_SwiftModule__00024closureLongConsumer__Ljava_util_function_LongConsumer_2(environment: JNIEnvironment!, thisClass: JNITypes.jclass, closure: JNITypes.jobject?) {
          SwiftModule.closureLongConsumer(closure: {
            let class$ = environment.swiftInterface.GetObjectClass(environment, closure)
            let methodID$ = environment.swiftInterface.GetMethodID(environment, class$, "accept", "(J)V")!
            environment.swiftInterface.DeleteLocalRef(environment, class$)
            let arguments$: [JNITypes.jvalue] = [_0.getJValue(in: environment)]
            environment.swiftInterface.CallVoidMethodA(environment, closure, methodID$, arguments$)
          }
          )
        }
        """
      ]
    )
  }

  @Test
  func closureDoubleConsumer_swiftThunks() throws {
    try assertOutput(
      input: source,
      .jni,
      .swift,
      detectChunkByInitialLines: 1,
      expectedChunks: [
        """
        @_cdecl("Java_com_example_swift_SwiftModule__00024closureDoubleConsumer__Ljava_util_function_DoubleConsumer_2")
        public func Java_com_example_swift_SwiftModule__00024closureDoubleConsumer__Ljava_util_function_DoubleConsumer_2(environment: JNIEnvironment!, thisClass: JNITypes.jclass, closure: JNITypes.jobject?) {
          SwiftModule.closureDoubleConsumer(closure: {
            let class$ = environment.swiftInterface.GetObjectClass(environment, closure)
            let methodID$ = environment.swiftInterface.GetMethodID(environment, class$, "accept", "(D)V")!
            environment.swiftInterface.DeleteLocalRef(environment, class$)
            let arguments$: [JNITypes.jvalue] = [_0.getJValue(in: environment)]
            environment.swiftInterface.CallVoidMethodA(environment, closure, methodID$, arguments$)
          }
          )
        }
        """
      ]
    )
  }

  @Test
  func closureIntPredicate_swiftThunks() throws {
    try assertOutput(
      input: source,
      .jni,
      .swift,
      detectChunkByInitialLines: 1,
      expectedChunks: [
        """
        @_cdecl("Java_com_example_swift_SwiftModule__00024closureIntPredicate__Ljava_util_function_IntPredicate_2")
        public func Java_com_example_swift_SwiftModule__00024closureIntPredicate__Ljava_util_function_IntPredicate_2(environment: JNIEnvironment!, thisClass: JNITypes.jclass, closure: JNITypes.jobject?) {
          SwiftModule.closureIntPredicate(closure: {
            let class$ = environment.swiftInterface.GetObjectClass(environment, closure)
            let methodID$ = environment.swiftInterface.GetMethodID(environment, class$, "test", "(I)Z")!
            environment.swiftInterface.DeleteLocalRef(environment, class$)
            let arguments$: [JNITypes.jvalue] = [_0.getJValue(in: environment)]
            return Bool(fromJNI: environment.swiftInterface.CallBooleanMethodA(environment, closure, methodID$, arguments$), in: environment)
          }
          )
        }
        """
      ]
    )
  }

  @Test
  func closureLongPredicate_swiftThunks() throws {
    try assertOutput(
      input: source,
      .jni,
      .swift,
      detectChunkByInitialLines: 1,
      expectedChunks: [
        """
        @_cdecl("Java_com_example_swift_SwiftModule__00024closureLongPredicate__Ljava_util_function_LongPredicate_2")
        public func Java_com_example_swift_SwiftModule__00024closureLongPredicate__Ljava_util_function_LongPredicate_2(environment: JNIEnvironment!, thisClass: JNITypes.jclass, closure: JNITypes.jobject?) {
          SwiftModule.closureLongPredicate(closure: {
            let class$ = environment.swiftInterface.GetObjectClass(environment, closure)
            let methodID$ = environment.swiftInterface.GetMethodID(environment, class$, "test", "(J)Z")!
            environment.swiftInterface.DeleteLocalRef(environment, class$)
            let arguments$: [JNITypes.jvalue] = [_0.getJValue(in: environment)]
            return Bool(fromJNI: environment.swiftInterface.CallBooleanMethodA(environment, closure, methodID$, arguments$), in: environment)
          }
          )
        }
        """
      ]
    )
  }

  @Test
  func closureDoublePredicate_swiftThunks() throws {
    try assertOutput(
      input: source,
      .jni,
      .swift,
      detectChunkByInitialLines: 1,
      expectedChunks: [
        """
        @_cdecl("Java_com_example_swift_SwiftModule__00024closureDoublePredicate__Ljava_util_function_DoublePredicate_2")
        public func Java_com_example_swift_SwiftModule__00024closureDoublePredicate__Ljava_util_function_DoublePredicate_2(environment: JNIEnvironment!, thisClass: JNITypes.jclass, closure: JNITypes.jobject?) {
          SwiftModule.closureDoublePredicate(closure: {
            let class$ = environment.swiftInterface.GetObjectClass(environment, closure)
            let methodID$ = environment.swiftInterface.GetMethodID(environment, class$, "test", "(D)Z")!
            environment.swiftInterface.DeleteLocalRef(environment, class$)
            let arguments$: [JNITypes.jvalue] = [_0.getJValue(in: environment)]
            return Bool(fromJNI: environment.swiftInterface.CallBooleanMethodA(environment, closure, methodID$, arguments$), in: environment)
          }
          )
        }
        """
      ]
    )
  }

  @Test
  func closureIntUnaryOperator_swiftThunks() throws {
    try assertOutput(
      input: source,
      .jni,
      .swift,
      detectChunkByInitialLines: 1,
      expectedChunks: [
        """
        @_cdecl("Java_com_example_swift_SwiftModule__00024closureIntUnaryOperator__Ljava_util_function_IntUnaryOperator_2")
        public func Java_com_example_swift_SwiftModule__00024closureIntUnaryOperator__Ljava_util_function_IntUnaryOperator_2(environment: JNIEnvironment!, thisClass: JNITypes.jclass, closure: JNITypes.jobject?) {
          SwiftModule.closureIntUnaryOperator(closure: {
            let class$ = environment.swiftInterface.GetObjectClass(environment, closure)
            let methodID$ = environment.swiftInterface.GetMethodID(environment, class$, "applyAsInt", "(I)I")!
            environment.swiftInterface.DeleteLocalRef(environment, class$)
            let arguments$: [JNITypes.jvalue] = [_0.getJValue(in: environment)]
            return Int32(fromJNI: environment.swiftInterface.CallIntMethodA(environment, closure, methodID$, arguments$), in: environment)
          }
          )
        }
        """
      ]
    )
  }

  @Test
  func closureLongUnaryOperator_swiftThunks() throws {
    try assertOutput(
      input: source,
      .jni,
      .swift,
      detectChunkByInitialLines: 1,
      expectedChunks: [
        """
        @_cdecl("Java_com_example_swift_SwiftModule__00024closureLongUnaryOperator__Ljava_util_function_LongUnaryOperator_2")
        public func Java_com_example_swift_SwiftModule__00024closureLongUnaryOperator__Ljava_util_function_LongUnaryOperator_2(environment: JNIEnvironment!, thisClass: JNITypes.jclass, closure: JNITypes.jobject?) {
          SwiftModule.closureLongUnaryOperator(closure: {
            let class$ = environment.swiftInterface.GetObjectClass(environment, closure)
            let methodID$ = environment.swiftInterface.GetMethodID(environment, class$, "applyAsLong", "(J)J")!
            environment.swiftInterface.DeleteLocalRef(environment, class$)
            let arguments$: [JNITypes.jvalue] = [_0.getJValue(in: environment)]
            return Int64(fromJNI: environment.swiftInterface.CallLongMethodA(environment, closure, methodID$, arguments$), in: environment)
          }
          )
        }
        """
      ]
    )
  }

  @Test
  func closureDoubleToIntFunction_swiftThunks() throws {
    try assertOutput(
      input: source,
      .jni,
      .swift,
      detectChunkByInitialLines: 1,
      expectedChunks: [
        """
        @_cdecl("Java_com_example_swift_SwiftModule__00024closureDoubleToIntFunction__Ljava_util_function_DoubleToIntFunction_2")
        public func Java_com_example_swift_SwiftModule__00024closureDoubleToIntFunction__Ljava_util_function_DoubleToIntFunction_2(environment: JNIEnvironment!, thisClass: JNITypes.jclass, closure: JNITypes.jobject?) {
          SwiftModule.closureDoubleToIntFunction(closure: {
            let class$ = environment.swiftInterface.GetObjectClass(environment, closure)
            let methodID$ = environment.swiftInterface.GetMethodID(environment, class$, "applyAsInt", "(D)I")!
            environment.swiftInterface.DeleteLocalRef(environment, class$)
            let arguments$: [JNITypes.jvalue] = [_0.getJValue(in: environment)]
            return Int32(fromJNI: environment.swiftInterface.CallIntMethodA(environment, closure, methodID$, arguments$), in: environment)
          }
          )
        }
        """
      ]
    )
  }

  @Test
  func closureLongToIntFunction_swiftThunks() throws {
    try assertOutput(
      input: source,
      .jni,
      .swift,
      detectChunkByInitialLines: 1,
      expectedChunks: [
        """
        @_cdecl("Java_com_example_swift_SwiftModule__00024closureLongToIntFunction__Ljava_util_function_LongToIntFunction_2")
        public func Java_com_example_swift_SwiftModule__00024closureLongToIntFunction__Ljava_util_function_LongToIntFunction_2(environment: JNIEnvironment!, thisClass: JNITypes.jclass, closure: JNITypes.jobject?) {
          SwiftModule.closureLongToIntFunction(closure: {
            let class$ = environment.swiftInterface.GetObjectClass(environment, closure)
            let methodID$ = environment.swiftInterface.GetMethodID(environment, class$, "applyAsInt", "(J)I")!
            environment.swiftInterface.DeleteLocalRef(environment, class$)
            let arguments$: [JNITypes.jvalue] = [_0.getJValue(in: environment)]
            return Int32(fromJNI: environment.swiftInterface.CallIntMethodA(environment, closure, methodID$, arguments$), in: environment)
          }
          )
        }
        """
      ]
    )
  }

  @Test
  func closureDoubleToLongFunction_swiftThunks() throws {
    try assertOutput(
      input: source,
      .jni,
      .swift,
      detectChunkByInitialLines: 1,
      expectedChunks: [
        """
        @_cdecl("Java_com_example_swift_SwiftModule__00024closureDoubleToLongFunction__Ljava_util_function_DoubleToLongFunction_2")
        public func Java_com_example_swift_SwiftModule__00024closureDoubleToLongFunction__Ljava_util_function_DoubleToLongFunction_2(environment: JNIEnvironment!, thisClass: JNITypes.jclass, closure: JNITypes.jobject?) {
          SwiftModule.closureDoubleToLongFunction(closure: {
            let class$ = environment.swiftInterface.GetObjectClass(environment, closure)
            let methodID$ = environment.swiftInterface.GetMethodID(environment, class$, "applyAsLong", "(D)J")!
            environment.swiftInterface.DeleteLocalRef(environment, class$)
            let arguments$: [JNITypes.jvalue] = [_0.getJValue(in: environment)]
            return Int64(fromJNI: environment.swiftInterface.CallLongMethodA(environment, closure, methodID$, arguments$), in: environment)
          }
          )
        }
        """
      ]
    )
  }

  @Test
  func closureIntToLongFunction_swiftThunks() throws {
    try assertOutput(
      input: source,
      .jni,
      .swift,
      detectChunkByInitialLines: 1,
      expectedChunks: [
        """
        @_cdecl("Java_com_example_swift_SwiftModule__00024closureIntToLongFunction__Ljava_util_function_IntToLongFunction_2")
        public func Java_com_example_swift_SwiftModule__00024closureIntToLongFunction__Ljava_util_function_IntToLongFunction_2(environment: JNIEnvironment!, thisClass: JNITypes.jclass, closure: JNITypes.jobject?) {
          SwiftModule.closureIntToLongFunction(closure: {
            let class$ = environment.swiftInterface.GetObjectClass(environment, closure)
            let methodID$ = environment.swiftInterface.GetMethodID(environment, class$, "applyAsLong", "(I)J")!
            environment.swiftInterface.DeleteLocalRef(environment, class$)
            let arguments$: [JNITypes.jvalue] = [_0.getJValue(in: environment)]
            return Int64(fromJNI: environment.swiftInterface.CallLongMethodA(environment, closure, methodID$, arguments$), in: environment)
          }
          )
        }
        """
      ]
    )
  }

  @Test
  func closureIntToDoubleFunction_swiftThunks() throws {
    try assertOutput(
      input: source,
      .jni,
      .swift,
      detectChunkByInitialLines: 1,
      expectedChunks: [
        """
        @_cdecl("Java_com_example_swift_SwiftModule__00024closureIntToDoubleFunction__Ljava_util_function_IntToDoubleFunction_2")
        public func Java_com_example_swift_SwiftModule__00024closureIntToDoubleFunction__Ljava_util_function_IntToDoubleFunction_2(environment: JNIEnvironment!, thisClass: JNITypes.jclass, closure: JNITypes.jobject?) {
          SwiftModule.closureIntToDoubleFunction(closure: {
            let class$ = environment.swiftInterface.GetObjectClass(environment, closure)
            let methodID$ = environment.swiftInterface.GetMethodID(environment, class$, "applyAsDouble", "(I)D")!
            environment.swiftInterface.DeleteLocalRef(environment, class$)
            let arguments$: [JNITypes.jvalue] = [_0.getJValue(in: environment)]
            return Double(fromJNI: environment.swiftInterface.CallDoubleMethodA(environment, closure, methodID$, arguments$), in: environment)
          }
          )
        }
        """
      ]
    )
  }

  @Test
  func closureLongToDoubleFunction_swiftThunks() throws {
    try assertOutput(
      input: source,
      .jni,
      .swift,
      detectChunkByInitialLines: 1,
      expectedChunks: [
        """
        @_cdecl("Java_com_example_swift_SwiftModule__00024closureLongToDoubleFunction__Ljava_util_function_LongToDoubleFunction_2")
        public func Java_com_example_swift_SwiftModule__00024closureLongToDoubleFunction__Ljava_util_function_LongToDoubleFunction_2(environment: JNIEnvironment!, thisClass: JNITypes.jclass, closure: JNITypes.jobject?) {
          SwiftModule.closureLongToDoubleFunction(closure: {
            let class$ = environment.swiftInterface.GetObjectClass(environment, closure)
            let methodID$ = environment.swiftInterface.GetMethodID(environment, class$, "applyAsDouble", "(J)D")!
            environment.swiftInterface.DeleteLocalRef(environment, class$)
            let arguments$: [JNITypes.jvalue] = [_0.getJValue(in: environment)]
            return Double(fromJNI: environment.swiftInterface.CallDoubleMethodA(environment, closure, methodID$, arguments$), in: environment)
          }
          )
        }
        """
      ]
    )
  }


  @Test
  func closureDoubleUnaryOperator_swiftThunks() throws {
    try assertOutput(
      input: source,
      .jni,
      .swift,
      detectChunkByInitialLines: 1,
      expectedChunks: [
        """
        @_cdecl("Java_com_example_swift_SwiftModule__00024closureDoubleUnaryOperator__Ljava_util_function_DoubleUnaryOperator_2")
        public func Java_com_example_swift_SwiftModule__00024closureDoubleUnaryOperator__Ljava_util_function_DoubleUnaryOperator_2(environment: JNIEnvironment!, thisClass: JNITypes.jclass, closure: JNITypes.jobject?) {
          SwiftModule.closureDoubleUnaryOperator(closure: {
            let class$ = environment.swiftInterface.GetObjectClass(environment, closure)
            let methodID$ = environment.swiftInterface.GetMethodID(environment, class$, "applyAsDouble", "(D)D")!
            environment.swiftInterface.DeleteLocalRef(environment, class$)
            let arguments$: [JNITypes.jvalue] = [_0.getJValue(in: environment)]
            return Double(fromJNI: environment.swiftInterface.CallDoubleMethodA(environment, closure, methodID$, arguments$), in: environment)
          }
          )
        }
        """
      ]
    )
  }

  @Test
  func closureIntBinaryOperator_swiftThunks() throws {
    try assertOutput(
      input: source,
      .jni,
      .swift,
      detectChunkByInitialLines: 1,
      expectedChunks: [
        """
        @_cdecl("Java_com_example_swift_SwiftModule__00024closureIntBinaryOperator__Ljava_util_function_IntBinaryOperator_2")
        public func Java_com_example_swift_SwiftModule__00024closureIntBinaryOperator__Ljava_util_function_IntBinaryOperator_2(environment: JNIEnvironment!, thisClass: JNITypes.jclass, closure: JNITypes.jobject?) {
          SwiftModule.closureIntBinaryOperator(closure: {
            let class$ = environment.swiftInterface.GetObjectClass(environment, closure)
            let methodID$ = environment.swiftInterface.GetMethodID(environment, class$, "applyAsInt", "(II)I")!
            environment.swiftInterface.DeleteLocalRef(environment, class$)
            let arguments$: [JNITypes.jvalue] = [_0.getJValue(in: environment), _1.getJValue(in: environment)]
            return Int32(fromJNI: environment.swiftInterface.CallIntMethodA(environment, closure, methodID$, arguments$), in: environment)
          }
          )
        }
        """
      ]
    )
  }

  @Test
  func closureLongBinaryOperator_swiftThunks() throws {
    try assertOutput(
      input: source,
      .jni,
      .swift,
      detectChunkByInitialLines: 1,
      expectedChunks: [
        """
        @_cdecl("Java_com_example_swift_SwiftModule__00024closureLongBinaryOperator__Ljava_util_function_LongBinaryOperator_2")
        public func Java_com_example_swift_SwiftModule__00024closureLongBinaryOperator__Ljava_util_function_LongBinaryOperator_2(environment: JNIEnvironment!, thisClass: JNITypes.jclass, closure: JNITypes.jobject?) {
          SwiftModule.closureLongBinaryOperator(closure: {
            let class$ = environment.swiftInterface.GetObjectClass(environment, closure)
            let methodID$ = environment.swiftInterface.GetMethodID(environment, class$, "applyAsLong", "(JJ)J")!
            environment.swiftInterface.DeleteLocalRef(environment, class$)
            let arguments$: [JNITypes.jvalue] = [_0.getJValue(in: environment), _1.getJValue(in: environment)]
            return Int64(fromJNI: environment.swiftInterface.CallLongMethodA(environment, closure, methodID$, arguments$), in: environment)
          }
          )
        }
        """
      ]
    )
  }

  @Test
  func closureDoubleBinaryOperator_swiftThunks() throws {
    try assertOutput(
      input: source,
      .jni,
      .swift,
      detectChunkByInitialLines: 1,
      expectedChunks: [
        """
        @_cdecl("Java_com_example_swift_SwiftModule__00024closureDoubleBinaryOperator__Ljava_util_function_DoubleBinaryOperator_2")
        public func Java_com_example_swift_SwiftModule__00024closureDoubleBinaryOperator__Ljava_util_function_DoubleBinaryOperator_2(environment: JNIEnvironment!, thisClass: JNITypes.jclass, closure: JNITypes.jobject?) {
          SwiftModule.closureDoubleBinaryOperator(closure: {
            let class$ = environment.swiftInterface.GetObjectClass(environment, closure)
            let methodID$ = environment.swiftInterface.GetMethodID(environment, class$, "applyAsDouble", "(DD)D")!
            environment.swiftInterface.DeleteLocalRef(environment, class$)
            let arguments$: [JNITypes.jvalue] = [_0.getJValue(in: environment), _1.getJValue(in: environment)]
            return Double(fromJNI: environment.swiftInterface.CallDoubleMethodA(environment, closure, methodID$, arguments$), in: environment)
          }
          )
        }
        """
      ]
    )
  }

  @Test
  func closureWithArgumentsAndReturn_javaBindings() throws {
    try assertOutput(
      input: source,
      .jni,
      .java,
      expectedChunks: [
        """
        public static class closureWithArgumentsAndReturn {
          private closureWithArgumentsAndReturn() {}
          /** Corresponds to the Swift closure parameter of type {@code (Int64, Bool) -> Int64}. */
          @FunctionalInterface
          public interface closure {
            long apply(long _0, boolean _1);

            default long invoke(long _0, boolean _1) {
              return apply(_0, _1);
            }
          }
        }
        """,
        """
        /**
         * Downcall to Swift:
         * {@snippet lang=swift :
         * public func closureWithArgumentsAndReturn(closure: (Int64, Bool) -> Int64)
         * }
         */
        public static void closureWithArgumentsAndReturn(com.example.swift.SwiftModule.closureWithArgumentsAndReturn.closure closure) {
          SwiftModule.$closureWithArgumentsAndReturn(closure);
        }
        """,
        """
        private static native void $closureWithArgumentsAndReturn(com.example.swift.SwiftModule.closureWithArgumentsAndReturn.closure closure);
        """,
      ]
    )
  }

  @Test
  func closureWithArgumentsAndReturn_swiftThunks() throws {
    try assertOutput(
      input: source,
      .jni,
      .swift,
      detectChunkByInitialLines: 1,
      expectedChunks: [
        """
        @_cdecl("Java_com_example_swift_SwiftModule__00024closureWithArgumentsAndReturn__Lcom_example_swift_SwiftModule_00024closureWithArgumentsAndReturn_00024closure_2")
        public func Java_com_example_swift_SwiftModule__00024closureWithArgumentsAndReturn__Lcom_example_swift_SwiftModule_00024closureWithArgumentsAndReturn_00024closure_2(environment: JNIEnvironment!, thisClass: JNITypes.jclass, closure: JNITypes.jobject?) {
          SwiftModule.closureWithArgumentsAndReturn(closure: { _0, _1 in
            let class$ = environment.swiftInterface.GetObjectClass(environment, closure)
            let methodID$ = environment.swiftInterface.GetMethodID(environment, class$, "apply", "(JZ)J")!
            environment.swiftInterface.DeleteLocalRef(environment, class$)
            let arguments$: [JNITypes.jvalue] = [_0.getJValue(in: environment), _1.getJValue(in: environment)]
            return Int64(fromJNI: environment.swiftInterface.CallLongMethodA(environment, closure, methodID$, arguments$), in: environment)
          }
          )
        }
        """
      ]
    )
  }
}
