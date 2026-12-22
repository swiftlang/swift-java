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
struct JNIDictionaryTest {

  @Test("Import: () -> [String: Int64] (Java)")
  func stringToInt64Dictionary_result_java() throws {
    try assertOutput(
      input: "public func f() -> [String: Int64] {}",
      .jni,
      .java,
      detectChunkByInitialLines: 1,
      expectedChunks: [
        """
        public static org.swift.swiftkit.core.collections.SwiftDictionaryMap<java.lang.String, java.lang.Long> f(SwiftArena swiftArena) {
          return org.swift.swiftkit.core.collections.SwiftDictionaryMap.<java.lang.String, java.lang.Long>wrapMemoryAddressUnsafe(SwiftModule.$f(), swiftArena);
        }
        """,
        """
        private static native long $f();
        """,
      ]
    )
  }

  @Test("Import: () -> [String: Int64] (Swift)")
  func stringToInt64Dictionary_result_swift() throws {
    try assertOutput(
      input: "public func f() -> [String: Int64] {}",
      .jni,
      .swift,
      detectChunkByInitialLines: 1,
      expectedChunks: [
        """
        @_cdecl("Java_com_example_swift_SwiftModule__00024f__")
        public func Java_com_example_swift_SwiftModule__00024f__(environment: JNIEnvironment!, thisClass: JNITypes.jclass) -> jlong {
          return SwiftModule.f().dictionaryGetJNIValue(in: environment, keyBridge: JavaBoxableBridge<String>.self, valueBridge: JavaBoxableBridge<Int64>.self)
        }
        """
      ]
    )
  }

  @Test("Import: ([String: Int64]) -> Void (Java)")
  func stringToInt64Dictionary_param_java() throws {
    try assertOutput(
      input: "public func f(dict: [String: Int64]) {}",
      .jni,
      .java,
      detectChunkByInitialLines: 1,
      expectedChunks: [
        """
        public static void f(org.swift.swiftkit.core.collections.SwiftDictionaryMap<java.lang.String, java.lang.Long> dict) {
          SwiftModule.$f(java.util.Objects.requireNonNull(dict, "dict must not be null").$memoryAddress());
        }
        """,
        """
        private static native void $f(long dict);
        """,
      ]
    )
  }

  @Test("Import: ([String: Int64]) -> Void (Swift)")
  func stringToInt64Dictionary_param_swift() throws {
    try assertOutput(
      input: "public func f(dict: [String: Int64]) {}",
      .jni,
      .swift,
      detectChunkByInitialLines: 1,
      expectedChunks: [
        """
        @_cdecl("Java_com_example_swift_SwiftModule__00024f__J")
        public func Java_com_example_swift_SwiftModule__00024f__J(environment: JNIEnvironment!, thisClass: JNITypes.jclass, dict: jlong) {
          SwiftModule.f(dict: [String: Int64](fromJNI: dict, in: environment, keyBridge: JavaBoxableBridge<String>.self, valueBridge: JavaBoxableBridge<Int64>.self))
        }
        """
      ]
    )
  }

  @Test("Import: ([String: Int64]) -> [String: Int64] (Java)")
  func stringToInt64Dictionary_roundtrip_java() throws {
    try assertOutput(
      input: "public func f(dict: [String: Int64]) -> [String: Int64] {}",
      .jni,
      .java,
      detectChunkByInitialLines: 1,
      expectedChunks: [
        """
        public static org.swift.swiftkit.core.collections.SwiftDictionaryMap<java.lang.String, java.lang.Long> f(org.swift.swiftkit.core.collections.SwiftDictionaryMap<java.lang.String, java.lang.Long> dict, SwiftArena swiftArena) {
          return org.swift.swiftkit.core.collections.SwiftDictionaryMap.<java.lang.String, java.lang.Long>wrapMemoryAddressUnsafe(SwiftModule.$f(java.util.Objects.requireNonNull(dict, "dict must not be null").$memoryAddress()), swiftArena);
        }
        """,
        """
        private static native long $f(long dict);
        """,
      ]
    )
  }

  @Test("Import: ([String: Int64]) -> [String: Int64] (Swift)")
  func stringToInt64Dictionary_roundtrip_swift() throws {
    try assertOutput(
      input: "public func f(dict: [String: Int64]) -> [String: Int64] {}",
      .jni,
      .swift,
      detectChunkByInitialLines: 1,
      expectedChunks: [
        """
        @_cdecl("Java_com_example_swift_SwiftModule__00024f__J")
        public func Java_com_example_swift_SwiftModule__00024f__J(environment: JNIEnvironment!, thisClass: JNITypes.jclass, dict: jlong) -> jlong {
          return SwiftModule.f(dict: [String: Int64](fromJNI: dict, in: environment, keyBridge: JavaBoxableBridge<String>.self, valueBridge: JavaBoxableBridge<Int64>.self)).dictionaryGetJNIValue(in: environment, keyBridge: JavaBoxableBridge<String>.self, valueBridge: JavaBoxableBridge<Int64>.self)
        }
        """
      ]
    )
  }

  @Test("Import: (Dictionary<String, Int64>) -> Dictionary<String, Int64> (Java)")
  func dictionary_explicitType_java() throws {
    try assertOutput(
      input: "public func f(dict: Dictionary<String, Int64>) -> Dictionary<String, Int64> {}",
      .jni,
      .java,
      detectChunkByInitialLines: 1,
      expectedChunks: [
        """
        public static org.swift.swiftkit.core.collections.SwiftDictionaryMap<java.lang.String, java.lang.Long> f(org.swift.swiftkit.core.collections.SwiftDictionaryMap<java.lang.String, java.lang.Long> dict, SwiftArena swiftArena) {
          return org.swift.swiftkit.core.collections.SwiftDictionaryMap.<java.lang.String, java.lang.Long>wrapMemoryAddressUnsafe(SwiftModule.$f(java.util.Objects.requireNonNull(dict, "dict must not be null").$memoryAddress()), swiftArena);
        }
        """,
        """
        private static native long $f(long dict);
        """,
      ]
    )
  }

  @Test("Import: (Dictionary<String, Int64>) -> Dictionary<String, Int64> (Swift)")
  func dictionary_explicitType_swift() throws {
    try assertOutput(
      input: "public func f(dict: Dictionary<String, Int64>) -> Dictionary<String, Int64> {}",
      .jni,
      .swift,
      detectChunkByInitialLines: 1,
      expectedChunks: [
        """
        @_cdecl("Java_com_example_swift_SwiftModule__00024f__J")
        public func Java_com_example_swift_SwiftModule__00024f__J(environment: JNIEnvironment!, thisClass: JNITypes.jclass, dict: jlong) -> jlong {
          return SwiftModule.f(dict: [String: Int64](fromJNI: dict, in: environment, keyBridge: JavaBoxableBridge<String>.self, valueBridge: JavaBoxableBridge<Int64>.self)).dictionaryGetJNIValue(in: environment, keyBridge: JavaBoxableBridge<String>.self, valueBridge: JavaBoxableBridge<Int64>.self)
        }
        """
      ]
    )
  }

  // ==== ---------------------------------------------------------------------
  // MARK: Different value types

  @Test("Import: () -> [String: Bool] (Java)")
  func stringToBoolDictionary_result_java() throws {
    try assertOutput(
      input: "public func f() -> [String: Bool] {}",
      .jni,
      .java,
      detectChunkByInitialLines: 1,
      expectedChunks: [
        """
        public static org.swift.swiftkit.core.collections.SwiftDictionaryMap<java.lang.String, java.lang.Boolean> f(SwiftArena swiftArena) {
          return org.swift.swiftkit.core.collections.SwiftDictionaryMap.<java.lang.String, java.lang.Boolean>wrapMemoryAddressUnsafe(SwiftModule.$f(), swiftArena);
        }
        """
      ]
    )
  }

  @Test("Import: () -> [String: Double] (Java)")
  func stringToDoubleDictionary_result_java() throws {
    try assertOutput(
      input: "public func f() -> [String: Double] {}",
      .jni,
      .java,
      detectChunkByInitialLines: 1,
      expectedChunks: [
        """
        public static org.swift.swiftkit.core.collections.SwiftDictionaryMap<java.lang.String, java.lang.Double> f(SwiftArena swiftArena) {
          return org.swift.swiftkit.core.collections.SwiftDictionaryMap.<java.lang.String, java.lang.Double>wrapMemoryAddressUnsafe(SwiftModule.$f(), swiftArena);
        }
        """
      ]
    )
  }

  @Test("Import: () -> [Int64: String] (Java) — non-String key")
  func int64ToStringDictionary_result_java() throws {
    try assertOutput(
      input: "public func f() -> [Int64: String] {}",
      .jni,
      .java,
      detectChunkByInitialLines: 1,
      expectedChunks: [
        """
        public static org.swift.swiftkit.core.collections.SwiftDictionaryMap<java.lang.Long, java.lang.String> f(SwiftArena swiftArena) {
          return org.swift.swiftkit.core.collections.SwiftDictionaryMap.<java.lang.Long, java.lang.String>wrapMemoryAddressUnsafe(SwiftModule.$f(), swiftArena);
        }
        """
      ]
    )
  }

  @Test("Import: () -> [Int32: Float] (Java)")
  func int32ToFloatDictionary_result_java() throws {
    try assertOutput(
      input: "public func f() -> [Int32: Float] {}",
      .jni,
      .java,
      detectChunkByInitialLines: 1,
      expectedChunks: [
        """
        public static org.swift.swiftkit.core.collections.SwiftDictionaryMap<java.lang.Integer, java.lang.Float> f(SwiftArena swiftArena) {
          return org.swift.swiftkit.core.collections.SwiftDictionaryMap.<java.lang.Integer, java.lang.Float>wrapMemoryAddressUnsafe(SwiftModule.$f(), swiftArena);
        }
        """
      ]
    )
  }

  // ==== ---------------------------------------------------------------------
  // MARK: Multiple dictionary parameters

  @Test("Import: ([String: Int64], [String: Bool]) -> Void (Java)")
  func multipleDictionaryParams_java() throws {
    try assertOutput(
      input: "public func f(a: [String: Int64], b: [String: Bool]) {}",
      .jni,
      .java,
      detectChunkByInitialLines: 1,
      expectedChunks: [
        """
        public static void f(org.swift.swiftkit.core.collections.SwiftDictionaryMap<java.lang.String, java.lang.Long> a, org.swift.swiftkit.core.collections.SwiftDictionaryMap<java.lang.String, java.lang.Boolean> b) {
          SwiftModule.$f(java.util.Objects.requireNonNull(a, "a must not be null").$memoryAddress(), java.util.Objects.requireNonNull(b, "b must not be null").$memoryAddress());
        }
        """,
        """
        private static native void $f(long a, long b);
        """,
      ]
    )
  }

  @Test("Import: ([String: Int64], [String: Bool]) -> Void (Swift)")
  func multipleDictionaryParams_swift() throws {
    try assertOutput(
      input: "public func f(a: [String: Int64], b: [String: Bool]) {}",
      .jni,
      .swift,
      detectChunkByInitialLines: 1,
      expectedChunks: [
        """
        @_cdecl("Java_com_example_swift_SwiftModule__00024f__JJ")
        public func Java_com_example_swift_SwiftModule__00024f__JJ(environment: JNIEnvironment!, thisClass: JNITypes.jclass, a: jlong, b: jlong) {
          SwiftModule.f(a: [String: Int64](fromJNI: a, in: environment, keyBridge: JavaBoxableBridge<String>.self, valueBridge: JavaBoxableBridge<Int64>.self), b: [String: Bool](fromJNI: b, in: environment, keyBridge: JavaBoxableBridge<String>.self, valueBridge: JavaBoxableBridge<Bool>.self))
        }
        """
      ]
    )
  }

  // ==== ---------------------------------------------------------------------
  // MARK: Dictionary with other parameter types

  @Test("Import: ([String: Int64], String, Int64) -> [String: Int64] (Java)")
  func dictionaryWithPrimitiveParams_java() throws {
    try assertOutput(
      input: "public func f(dict: [String: Int64], key: String, value: Int64) -> [String: Int64] {}",
      .jni,
      .java,
      detectChunkByInitialLines: 1,
      expectedChunks: [
        """
        public static org.swift.swiftkit.core.collections.SwiftDictionaryMap<java.lang.String, java.lang.Long> f(org.swift.swiftkit.core.collections.SwiftDictionaryMap<java.lang.String, java.lang.Long> dict, java.lang.String key, long value, SwiftArena swiftArena) {
          return org.swift.swiftkit.core.collections.SwiftDictionaryMap.<java.lang.String, java.lang.Long>wrapMemoryAddressUnsafe(SwiftModule.$f(java.util.Objects.requireNonNull(dict, "dict must not be null").$memoryAddress(), key, value), swiftArena);
        }
        """,
        """
        private static native long $f(long dict, java.lang.String key, long value);
        """,
      ]
    )
  }

  @Test("Import: ([String: Int64], String, Int64) -> [String: Int64] (Swift)")
  func dictionaryWithPrimitiveParams_swift() throws {
    try assertOutput(
      input: "public func f(dict: [String: Int64], key: String, value: Int64) -> [String: Int64] {}",
      .jni,
      .swift,
      detectChunkByInitialLines: 1,
      expectedChunks: [
        """
        @_cdecl("Java_com_example_swift_SwiftModule__00024f__JLjava_lang_String_2J")
        public func Java_com_example_swift_SwiftModule__00024f__JLjava_lang_String_2J(environment: JNIEnvironment!, thisClass: JNITypes.jclass, dict: jlong, key: JNITypes.jstring?, value: jlong) -> jlong {
          return SwiftModule.f(dict: [String: Int64](fromJNI: dict, in: environment, keyBridge: JavaBoxableBridge<String>.self, valueBridge: JavaBoxableBridge<Int64>.self), key: String(fromJNI: key, in: environment), value: Int64(fromJNI: value, in: environment)).dictionaryGetJNIValue(in: environment, keyBridge: JavaBoxableBridge<String>.self, valueBridge: JavaBoxableBridge<Int64>.self)
        }
        """
      ]
    )
  }

  @Test("Import: () -> [UInt32: tuple] is unsupported")
  func tupleDictionaryValue_swift() throws {
    try assertOutput(
      input: """
        public enum ResponseType {
          case ok
        }

        public class BindingStore {
          public typealias RawResponse = (requestId: UInt32, stringResponse: String, responseType: ResponseType, finished: Bool)
          public static var completeResponses: [UInt32: RawResponse] = [:]
        }
        """,
      .jni,
      .swift,
      expectedChunks: [],
      notExpectedChunks: [
        """
        dictionaryGetJNIValue
        """,
        """
        getCompleteResponses
        """,
        """
        setCompleteResponses
        """,
      ]
    )
  }
}
