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

import Testing

@testable import JExtractSwiftLib

@Suite
struct JNIIntConversionChecksTests {
  private let signedSource = """
    public struct MyStruct {
      public var normalInt: Int = 0

      public init(normalInt: Int) {
          self.normalInt = normalInt
      }
    }
    """
  private let unsignedSource = """
    public struct MyStruct {
      public var unsignedInt: UInt = 0

      public init(unsignedInt: UInt) {
          self.unsignedInt = unsignedInt
      }
    }
    """
  private let optionalSignedSource = """
    public struct MyStruct {
      public var optionalInt: Int? = nil

      public init(optionalInt: Int?) {
          self.optionalInt = optionalInt
      }
    }
    """
  private let optionalUnsignedSource = """
    public struct MyStruct {
      public var optionalUInt: UInt? = nil

      public init(optionalUInt: UInt?) {
          self.optionalUInt = optionalUInt
      }
    }
    """
  private let signedFuncSource = """
    public struct MyStruct {
      public func dummyFunc(arg: Int) -> Int {
        return arg
      }
    }
    """
  private let unsignedFuncSource = """
    public struct MyStruct {
      public func dummyFunc(arg: UInt) -> UInt {
        return arg
      }
    }
    """
  private let enumSource = """
    public enum MyEnum {
      case firstCase
      case secondCase(UInt)
    }
    """

  @Test func generatesInitWithSignedCheck() throws {
    try assertOutput(
      input: signedSource,
      .jni,
      .swift,
      expectedChunks: [
        """
        @_cdecl("Java_com_example_swift_MyStruct__00024init__J")
        public func Java_com_example_swift_MyStruct__00024init__J(environment: JNIEnvironment!, thisClass: JNITypes.jclass, normalInt: jlong) -> jlong {
          let normalInt$indirect = Int64(fromJNI: normalInt, in: environment)
          #if _pointerBitWidth(_32)
          guard normalInt$indirect >= Int32.min && normalInt$indirect <= Int32.max else {
            environment.throwJavaException(javaException: .integerOverflow)
            return 0
        """,
        """
        #endif
        let result$value: MyStruct = MyStruct.init(normalInt: Int(normalInt$indirect))
        let result$ = UnsafeMutablePointer<MyStruct>.allocate(capacity: 1)
        result$.initialize(to: result$value)
        let resultBits$ = Int64(Int(bitPattern: result$))
        return resultBits$.getJNILocalRefValue(in: environment)
        """,
      ]
    )
  }

  @Test func geberatesInitWithUnsignedCheck() throws {
    try assertOutput(
      input: unsignedSource,
      .jni,
      .swift,
      expectedChunks: [
        """
        @_cdecl("Java_com_example_swift_MyStruct__00024init__J")
        public func Java_com_example_swift_MyStruct__00024init__J(environment: JNIEnvironment!, thisClass: JNITypes.jclass, unsignedInt: jlong) -> jlong {
          let unsignedInt$indirect = UInt64(fromJNI: unsignedInt, in: environment)
          #if _pointerBitWidth(_32)
          guard unsignedInt$indirect >= UInt32.min && unsignedInt$indirect <= UInt32.max else {
            environment.throwJavaException(javaException: .integerOverflow)
            return 0
        """,
        """
        #endif
        let result$value: MyStruct = MyStruct.init(unsignedInt: UInt(unsignedInt$indirect))
        let result$ = UnsafeMutablePointer<MyStruct>.allocate(capacity: 1)
        result$.initialize(to: result$value)
        let resultBits$ = Int64(Int(bitPattern: result$))
        return resultBits$.getJNILocalRefValue(in: environment)
        """,
      ]
    )
  }

  @Test func generatesOptionalInitWithSignedCheck() throws {
    try assertOutput(
      input: optionalSignedSource,
      .jni,
      .swift,
      expectedChunks: [
        """
        @_cdecl("Java_com_example_swift_MyStruct__00024init__BJ")
        public func Java_com_example_swift_MyStruct__00024init__BJ(environment: JNIEnvironment!, thisClass: JNITypes.jclass, optionalInt_discriminator: jbyte, optionalInt_value: jlong) -> jlong {
          let optionalInt$indirect = Int64(fromJNI: optionalInt_value, in: environment)
          #if _pointerBitWidth(_32)
          guard optionalInt$indirect >= Int32.min && optionalInt$indirect <= Int32.max else {
            environment.throwJavaException(javaException: .integerOverflow)
            return 0
        """,
        """
        #endif
        let result$value: MyStruct = MyStruct.init(optionalInt: optionalInt_discriminator == 1 ? Int(optionalInt$indirect) : nil)
        let result$ = UnsafeMutablePointer<MyStruct>.allocate(capacity: 1)
        result$.initialize(to: result$value)
        let resultBits$ = Int64(Int(bitPattern: result$))
        return resultBits$.getJNILocalRefValue(in: environment)
        """,
      ]
    )
  }

  @Test func generatesOptionalInitWithUnsignedCheck() throws {
    try assertOutput(
      input: optionalUnsignedSource,
      .jni,
      .swift,
      expectedChunks: [
        """
        @_cdecl("Java_com_example_swift_MyStruct__00024init__BJ")
        public func Java_com_example_swift_MyStruct__00024init__BJ(environment: JNIEnvironment!, thisClass: JNITypes.jclass, optionalUInt_discriminator: jbyte, optionalUInt_value: jlong) -> jlong {
          let optionalUInt$indirect = UInt64(fromJNI: optionalUInt_value, in: environment)
          #if _pointerBitWidth(_32)
          guard optionalUInt$indirect >= UInt32.min && optionalUInt$indirect <= UInt32.max else {
            environment.throwJavaException(javaException: .integerOverflow)
            return 0
        """,
        """
        #endif
        let result$value: MyStruct = MyStruct.init(optionalUInt: optionalUInt_discriminator == 1 ? UInt(optionalUInt$indirect) : nil)
        let result$ = UnsafeMutablePointer<MyStruct>.allocate(capacity: 1)
        result$.initialize(to: result$value)
        let resultBits$ = Int64(Int(bitPattern: result$))
        return resultBits$.getJNILocalRefValue(in: environment)
        """,
      ]
    )
  }

  @Test func generatesOptionalSignedGetterWithoutCheck() throws {
    try assertOutput(
      input: optionalSignedSource,
      .jni,
      .swift,
      expectedChunks: [
        """
        @_cdecl("Java_com_example_swift_MyStruct__00024getOptionalInt__J_3B")
        public func Java_com_example_swift_MyStruct__00024getOptionalInt__J_3B(environment: JNIEnvironment!, thisClass: JNITypes.jclass, selfPointer: jlong, result_discriminator$: JNITypes.jbyteArray?) -> jlong {
        """,
        """
        let result$: jlong
        if let innerResult$ = selfPointer$.pointee.optionalInt {
          result$ = Int64(innerResult$).getJNIValue(in: environment)
        """,
      ]
    )
  }

  @Test func generatesOptionalUnsignedGetterWithoutCheck() throws {
    try assertOutput(
      input: optionalUnsignedSource,
      .jni,
      .swift,
      expectedChunks: [
        """
        @_cdecl("Java_com_example_swift_MyStruct__00024getOptionalUInt__J_3B")
        public func Java_com_example_swift_MyStruct__00024getOptionalUInt__J_3B(environment: JNIEnvironment!, thisClass: JNITypes.jclass, selfPointer: jlong, result_discriminator$: JNITypes.jbyteArray?) -> jlong {
        """,
        """
        let result$: jlong
        if let innerResult$ = selfPointer$.pointee.optionalUInt {
          result$ = UInt64(innerResult$).getJNIValue(in: environment)
        """,
      ]
    )
  }

  @Test func generatesUnsignedSetterWithCheck() throws {
    try assertOutput(
      input: unsignedSource,
      .jni,
      .swift,
      expectedChunks: [
        """
        @_cdecl("Java_com_example_swift_MyStruct__00024setUnsignedInt__JJ")
        public func Java_com_example_swift_MyStruct__00024setUnsignedInt__JJ(environment: JNIEnvironment!, thisClass: JNITypes.jclass, newValue: jlong, selfPointer: jlong) {
          let newValue$indirect = UInt64(fromJNI: newValue, in: environment)
          #if _pointerBitWidth(_32)
            guard newValue$indirect >= UInt32.min && newValue$indirect <= UInt32.max else {
              environment.throwJavaException(javaException: .integerOverflow)
              return
        """,
        """
        #endif
        assert(selfPointer != 0, "selfPointer memory address was null")
        let selfPointerBits$ = Int(Int64(fromJNI: selfPointer, in: environment))
        let selfPointer$ = UnsafeMutablePointer<MyStruct>(bitPattern: selfPointerBits$)
        guard let selfPointer$ else {
          fatalError("selfPointer memory address was null in call to \\(#function)!")
        }
        selfPointer$.pointee.unsignedInt = UInt(newValue$indirect)
        """,
      ]
    )
  }

  @Test func generatesUnsignedGetterWithoutCheck() throws {
    try assertOutput(
      input: unsignedSource,
      .jni,
      .swift,
      expectedChunks: [
        """
        @_cdecl("Java_com_example_swift_MyStruct__00024getUnsignedInt__J")
        public func Java_com_example_swift_MyStruct__00024getUnsignedInt__J(environment: JNIEnvironment!, thisClass: JNITypes.jclass, selfPointer: jlong) -> jlong {
          assert(selfPointer != 0, "selfPointer memory address was null")
          let selfPointerBits$ = Int(Int64(fromJNI: selfPointer, in: environment))
          let selfPointer$ = UnsafeMutablePointer<MyStruct>(bitPattern: selfPointerBits$)
          guard let selfPointer$ else {
            fatalError("selfPointer memory address was null in call to \\(#function)!")
          }
          return UInt64(selfPointer$.pointee.unsignedInt).getJNILocalRefValue(in: environment)
        """
      ]
    )
  }

  @Test func generatesSignedSetterWithCheck() throws {
    try assertOutput(
      input: signedSource,
      .jni,
      .swift,
      expectedChunks: [
        """
        @_cdecl("Java_com_example_swift_MyStruct__00024setNormalInt__JJ")
        public func Java_com_example_swift_MyStruct__00024setNormalInt__JJ(environment: JNIEnvironment!, thisClass: JNITypes.jclass, newValue: jlong, selfPointer: jlong) {
        let newValue$indirect = Int64(fromJNI: newValue, in: environment)
        #if _pointerBitWidth(_32)
        guard newValue$indirect >= Int32.min && newValue$indirect <= Int32.max else {
          environment.throwJavaException(javaException: .integerOverflow)
          return
        """,
        """
        #endif
        assert(selfPointer != 0, "selfPointer memory address was null")
        let selfPointerBits$ = Int(Int64(fromJNI: selfPointer, in: environment))
        let selfPointer$ = UnsafeMutablePointer<MyStruct>(bitPattern: selfPointerBits$)
        guard let selfPointer$ else {
          fatalError("selfPointer memory address was null in call to \\(#function)!")
        }
        selfPointer$.pointee.normalInt = Int(newValue$indirect)
        """,
      ]
    )
  }

  @Test func generatesFuncWithSignedCheck() throws {
    try assertOutput(
      input: signedFuncSource,
      .jni,
      .swift,
      expectedChunks: [
        """
        @_cdecl("Java_com_example_swift_MyStruct__00024dummyFunc__JJ")
        public func Java_com_example_swift_MyStruct__00024dummyFunc__JJ(environment: JNIEnvironment!, thisClass: JNITypes.jclass, arg: jlong, selfPointer: jlong) -> jlong {
          let arg$indirect = Int64(fromJNI: arg, in: environment)
          #if _pointerBitWidth(_32)
          guard arg$indirect >= Int32.min && arg$indirect <= Int32.max else {
            environment.throwJavaException(javaException: .integerOverflow)
            return 0
        """,
        """
        #endif
        assert(selfPointer != 0, "selfPointer memory address was null")
        let selfPointerBits$ = Int(Int64(fromJNI: selfPointer, in: environment))
        let selfPointer$ = UnsafeMutablePointer<MyStruct>(bitPattern: selfPointerBits$)
        guard let selfPointer$ else {
          fatalError("selfPointer memory address was null in call to \\(#function)!")
        }
        return Int64(selfPointer$.pointee.dummyFunc(arg: Int(arg$indirect))).getJNILocalRefValue(in: environment)
        """,
      ]
    )
  }

  @Test func generatesFuncWithUnsignedCheck() throws {
    try assertOutput(
      input: unsignedFuncSource,
      .jni,
      .swift,
      expectedChunks: [
        """
        @_cdecl("Java_com_example_swift_MyStruct__00024dummyFunc__JJ")
        public func Java_com_example_swift_MyStruct__00024dummyFunc__JJ(environment: JNIEnvironment!, thisClass: JNITypes.jclass, arg: jlong, selfPointer: jlong) -> jlong {
          let arg$indirect = UInt64(fromJNI: arg, in: environment)
          #if _pointerBitWidth(_32)
          guard arg$indirect >= UInt32.min && arg$indirect <= UInt32.max else {
            environment.throwJavaException(javaException: .integerOverflow)
            return 0
        """,
        """
        assert(selfPointer != 0, "selfPointer memory address was null")
        let selfPointerBits$ = Int(Int64(fromJNI: selfPointer, in: environment))
        let selfPointer$ = UnsafeMutablePointer<MyStruct>(bitPattern: selfPointerBits$)
        guard let selfPointer$ else {
          fatalError("selfPointer memory address was null in call to \\(#function)!")
        }
        return UInt64(selfPointer$.pointee.dummyFunc(arg: UInt(arg$indirect))).getJNILocalRefValue(in: environment)
        """,
      ]
    )
  }

  @Test func generatesEnumCaseWithUnsignedCheck() throws {
    try assertOutput(
      input: enumSource,
      .jni,
      .swift,
      expectedChunks: [
        """
        @_cdecl("Java_com_example_swift_MyEnum__00024secondCase__J")
        public func Java_com_example_swift_MyEnum__00024secondCase__J(environment: JNIEnvironment!, thisClass: JNITypes.jclass, arg0: jlong) -> jlong {
          let arg0$indirect = UInt64(fromJNI: arg0, in: environment)
          #if _pointerBitWidth(_32)
          guard arg0$indirect >= UInt32.min && arg0$indirect <= UInt32.max else {
            environment.throwJavaException(javaException: .integerOverflow)
            return 0
        """,
        """
        #endif
        let result$value: MyEnum = MyEnum.secondCase(UInt(arg0$indirect))
        let result$ = UnsafeMutablePointer<MyEnum>.allocate(capacity: 1)
        result$.initialize(to: result$value)
        let resultBits$ = Int64(Int(bitPattern: result$))
        return resultBits$.getJNILocalRefValue(in: environment)
        """,
      ]
    )
  }
}
