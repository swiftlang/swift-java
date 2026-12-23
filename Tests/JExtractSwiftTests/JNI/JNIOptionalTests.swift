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
struct JNIOptionalTests {
  let source =
    """
    class MyClass { }

    public func optionalSugar(_ arg: Int64?) -> Int32?
    public func optionalExplicit(_ arg: Optional<String>) -> Optional<String>
    public func optionalClass(_ arg: MyClass?) -> MyClass?
    public func optionalJavaKitClass(_ arg: JavaLong?)
    public func optionalArray(_ arg: [Int64]?)
    """

  let classLookupTable = [
    "JavaLong": "java.lang.Long"
  ]

  @Test
  func optionalSugar_javaBindings() throws {
    try assertOutput(
      input: source,
      .jni,
      .java,
      javaClassLookupTable: classLookupTable,
      expectedChunks: [
        """
        /**
         * Downcall to Swift:
         * {@snippet lang=swift :
         * public func optionalSugar(_ arg: Int64?) -> Int32?
         * }
         */
        public static java.util.OptionalInt optionalSugar(java.util.OptionalLong arg) {
          long result_combined$ = SwiftModule.$optionalSugar((byte) (arg.isPresent() ? 1 : 0), arg.orElse(0L));
          byte result_discriminator$ = (byte) (result_combined$ & 0xFF);
          int result_value$ = (int) (result_combined$ >> 32);
          return result_discriminator$ == 1 ? java.util.OptionalInt.of(result_value$) : java.util.OptionalInt.empty();
        }
        """,
        """
        private static native long $optionalSugar(byte arg_discriminator, long arg_value);
        """,
      ]
    )
  }

  @Test
  func optionalSugar_swiftThunks() throws {
    try assertOutput(
      input: source,
      .jni,
      .swift,
      detectChunkByInitialLines: 1,
      javaClassLookupTable: classLookupTable,
      expectedChunks: [
        """
        @_cdecl("Java_com_example_swift_SwiftModule__00024optionalSugar__BJ")
        public func Java_com_example_swift_SwiftModule__00024optionalSugar__BJ(environment: JNIEnvironment!, thisClass: JNITypes.jclass, arg_discriminator: jbyte, arg_value: jlong) -> jlong {
          let result_value$ = SwiftModule.optionalSugar(arg_discriminator == 1 ? Int64(fromJNI: arg_value, in: environment) : nil).map {
            Int64($0) << 32 | Int64(1)
          } ?? 0
          return result_value$.getJNILocalRefValue(in: environment)
        }
        """
      ]
    )
  }

  @Test
  func optionalExplicit_javaBindings() throws {
    try assertOutput(
      input: source,
      .jni,
      .java,
      javaClassLookupTable: classLookupTable,
      expectedChunks: [
        """
        /**
         * Downcall to Swift:
         * {@snippet lang=swift :
         * public func optionalExplicit(_ arg: Optional<String>) -> Optional<String>
         * }
         */
        public static java.util.Optional<java.lang.String> optionalExplicit(java.util.Optional<java.lang.String> arg) {
          byte[] result$_discriminator$ = new byte[1];
          java.lang.String result$ = SwiftModule.$optionalExplicit((byte) (arg.isPresent() ? 1 : 0), arg.orElse(null), result$_discriminator$);
          return (result$_discriminator$[0] == 1) ? java.util.Optional.of(result$) : java.util.Optional.empty();
        }
        """,
        """
        private static native java.lang.String $optionalExplicit(byte arg_discriminator, java.lang.String arg_value, byte[] result_discriminator$);
        """,
      ]
    )
  }

  @Test
  func optionalExplicit_swiftThunks() throws {
    try assertOutput(
      input: source,
      .jni,
      .swift,
      detectChunkByInitialLines: 1,
      javaClassLookupTable: classLookupTable,
      expectedChunks: [
        """
        @_cdecl("Java_com_example_swift_SwiftModule__00024optionalExplicit__BLjava_lang_String_2_3B")
        public func Java_com_example_swift_SwiftModule__00024optionalExplicit__BLjava_lang_String_2_3B(environment: JNIEnvironment!, thisClass: JNITypes.jclass, arg_discriminator: jbyte, arg_value: JNITypes.jstring?, result_discriminator$: JNITypes.jbyteArray?) -> JNITypes.jstring? {
          let result$: JNITypes.jstring?
          if let innerResult$ = SwiftModule.optionalExplicit(arg_discriminator == 1 ? String(fromJNI: arg_value, in: environment) : nil) {
            result$ = innerResult$.getJNIValue(in: environment)
            var flag$ = Int8(1)
            environment.swiftInterface.SetByteArrayRegion(environment, result_discriminator$, 0, 1, &flag$)
          }
          else {
            result$ = nil
            var flag$ = Int8(0)
            environment.swiftInterface.SetByteArrayRegion(environment, result_discriminator$, 0, 1, &flag$)
          }
          return result$
        }
        """
      ]
    )
  }

  @Test
  func optionalClass_javaBindings() throws {
    try assertOutput(
      input: source,
      .jni,
      .java,
      javaClassLookupTable: classLookupTable,
      expectedChunks: [
        """
        /**
         * Downcall to Swift:
         * {@snippet lang=swift :
         * public func optionalClass(_ arg: MyClass?) -> MyClass?
         * }
         */
        public static java.util.Optional<MyClass> optionalClass(java.util.Optional<MyClass> arg, SwiftArena swiftArena) {
          byte[] result$_discriminator$ = new byte[1];
          long result$ = SwiftModule.$optionalClass(arg.map(MyClass::$memoryAddress).orElse(0L), result$_discriminator$);
          return (result$_discriminator$[0] == 1) ? java.util.Optional.of(MyClass.wrapMemoryAddressUnsafe(result$, swiftArena)) : java.util.Optional.empty();
        }
        """,
        """
        private static native long $optionalClass(long arg, byte[] result_discriminator$);
        """,
      ]
    )
  }

  @Test
  func optionalClass_swiftThunks() throws {
    try assertOutput(
      input: source,
      .jni,
      .swift,
      detectChunkByInitialLines: 1,
      javaClassLookupTable: classLookupTable,
      expectedChunks: [
        """
        @_cdecl("Java_com_example_swift_SwiftModule__00024optionalClass__J_3B")
        public func Java_com_example_swift_SwiftModule__00024optionalClass__J_3B(environment: JNIEnvironment!, thisClass: JNITypes.jclass, arg: jlong, result_discriminator$: JNITypes.jbyteArray?) -> jlong {
          let argBits$ = Int(Int64(fromJNI: arg, in: environment))
          let arg$ = UnsafeMutablePointer<MyClass>(bitPattern: argBits$)
          let result$: jlong
          if let innerResult$ = SwiftModule.optionalClass(arg$?.pointee) {
            let resultWrapped$value: MyClass = innerResult$
            let resultWrapped$ = UnsafeMutablePointer<MyClass>.allocate(capacity: 1)
            resultWrapped$.initialize(to: resultWrapped$value)
            let resultWrappedBits$ = Int64(Int(bitPattern: resultWrapped$))
            result$ = resultWrappedBits$.getJNILocalRefValue(in: environment)
            var flag$ = Int8(1)
            environment.swiftInterface.SetByteArrayRegion(environment, result_discriminator$, 0, 1, &flag$)
          }
          else {
            result$ = 0
            var flag$ = Int8(0)
            environment.swiftInterface.SetByteArrayRegion(environment, result_discriminator$, 0, 1, &flag$)
          }
          return result$
        }
        """
      ]
    )
  }

  @Test
  func optionalJavaKitClass_javaBindings() throws {
    try assertOutput(
      input: source,
      .jni,
      .java,
      javaClassLookupTable: classLookupTable,
      expectedChunks: [
        """
        /**
         * Downcall to Swift:
         * {@snippet lang=swift :
         * public func optionalJavaKitClass(_ arg: JavaLong?)
         * }
         */
        public static void optionalJavaKitClass(java.util.Optional<java.lang.Long> arg) {
          SwiftModule.$optionalJavaKitClass(arg.orElse(null));
        }
        """,
        """
        private static native void $optionalJavaKitClass(java.lang.Long arg);
        """,
      ]
    )
  }

  @Test
  func optionalJavaKitClass_swiftThunks() throws {
    try assertOutput(
      input: source,
      .jni,
      .swift,
      detectChunkByInitialLines: 1,
      javaClassLookupTable: classLookupTable,
      expectedChunks: [
        """
        @_cdecl("Java_com_example_swift_SwiftModule__00024optionalJavaKitClass__Ljava_lang_Long_2")
        public func Java_com_example_swift_SwiftModule__00024optionalJavaKitClass__Ljava_lang_Long_2(environment: JNIEnvironment!, thisClass: JNITypes.jclass, arg: JNITypes.jobject?) {
          SwiftModule.optionalJavaKitClass(arg.map {
            return JavaLong(javaThis: $0, environment: environment)
          }
          )
        }
        """
      ]
    )
  }

  @Test
  func optionalArray_javaBindings() throws {
    try assertOutput(
      input: source,
      .jni,
      .java,
      javaClassLookupTable: classLookupTable,
      expectedChunks: [
        """
        /**
         * Downcall to Swift:
         * {@snippet lang=swift :
         * public func optionalArray(_ arg: [Int64]?)
         * }
         */
        public static void optionalArray(java.util.Optional<long[]> arg) {
          SwiftModule.$optionalArray((byte) (arg.isPresent() ? 1 : 0), arg.orElse(null));
        }
        """,
        """
        private static native void $optionalArray(byte arg_discriminator, long[] arg_value);
        """,
      ]
    )
  }

  @Test
  func optionalArray_swiftThunks() throws {
    try assertOutput(
      input: source,
      .jni,
      .swift,
      detectChunkByInitialLines: 1,
      javaClassLookupTable: classLookupTable,
      expectedChunks: [
        """
        @_cdecl("Java_com_example_swift_SwiftModule__00024optionalArray__B_3J")
        public func Java_com_example_swift_SwiftModule__00024optionalArray__B_3J(environment: JNIEnvironment!, thisClass: JNITypes.jclass, arg_discriminator: jbyte, arg_value: JNITypes.jlongArray?) {
          SwiftModule.optionalArray(arg_discriminator == 1 ? [Int64](fromJNI: arg_value, in: environment) : nil)
        }
        """
      ]
    )
  }

  @Test
  func optionalTuple() throws {
    let input = """
      public struct Foo {}
      public func optionalTuple() -> (Int64?, Foo)? {
        (42, Foo())
      }
      """

    try assertOutput(
      input: input,
      .jni,
      .java,
      detectChunkByInitialLines: 2,
      expectedChunks: [
        """
        byte[] result$_discriminator$ = new byte[1];
        byte[] resultWrapped$_0$$_discriminator$ = new byte[1];
        long[] resultWrapped$_0$ = new long[1];
        long[] resultWrapped$_1$ = new long[1];
        SwiftModule.$optionalTuple(result$_discriminator$, resultWrapped$_0$$_discriminator$, resultWrapped$_0$, resultWrapped$_1$);
        """,
        """
        private static native void $optionalTuple(byte[] result_discriminator$, byte[] resultWrapped_0$_discriminator$, long[] resultWrapped_0$, long[] resultWrapped_1$);
        """,
      ]
    )
  }
}
