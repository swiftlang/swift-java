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
struct JNIJobjectBridgeTests {
  @Test("JNI generates explicit bridges for dictionary element types")
  func generatesBridgeDeclaration() throws {
    try assertOutput(
      input: """
        public struct ReefFish {}
        public func f(dict: [Int: ReefFish]) -> [Int: ReefFish] {}
        """,
      .jni,
      .swift,
      detectChunkByInitialLines: 1,
      expectedChunks: [
        """
        private enum _JNI_ReefFish {
          private static let wrapMemoryAddressUnsafeMethod = _JNIMethodIDCache.Method(
            name: "wrapMemoryAddressUnsafe",
            signature: "(JLorg/swift/swiftkit/core/SwiftArena;)Lcom/example/swift/ReefFish;",
            isStatic: true
          )

          private static let cache = _JNIMethodIDCache(
            className: "com/example/swift/ReefFish",
            methods: [wrapMemoryAddressUnsafeMethod]
          )
          static var javaClass: JNITypes.jclass {
            cache.javaClass
          }
          static var wrapMemoryAddressUnsafe: jmethodID {
            cache[wrapMemoryAddressUnsafeMethod]!
          }
        """,
        """
        public struct _JNIBridge_ReefFish: JextractedTypeBridge {
          public typealias SwiftType = ReefFish

          public static var javaClass: JNITypes.jclass {
            _JNI_ReefFish.javaClass
          } 

          public static var wrapMemoryAddressUnsafe: jmethodID {
            _JNI_ReefFish.wrapMemoryAddressUnsafe
          }
        }
        """,
        """
        return SwiftModule.f(dict: [Int: ReefFish](fromJNI: dict, in: environment, keyBridge: JavaBoxableBridge<Int>.self, valueBridge: _JNIBridge_ReefFish.self)).dictionaryGetJNIValue(in: environment, keyBridge: JavaBoxableBridge<Int>.self, valueBridge: _JNIBridge_ReefFish.self)
        """,
      ]
    )
  }


  @Test("JNI generates explicit bridges for generic dictionary keys and values")
  func generatesBridgeDeclarationForGenericType() throws {
    try assertOutput(
      input: """
        public struct MyID<T: Hashable, U>: Hashable {}
        public struct MyValue<T, O, E> where O : Swift.Comparable, E : Swift.Error {}
        public enum Never: Error {}
        public func f() -> [MyID<Int, Bool>: MyValue<Int, Bool, Never>] {}
        """,
      .jni,
      .swift,
      detectChunkByInitialLines: 1,
      expectedChunks: [
        """
        public struct _JNIBridge_MyID<T: Hashable, U>: JextractedGenericTypeBridge {
          public typealias SwiftType = MyID<T, U>
        """,
        """
        public struct _JNIBridge_MyValue<T, O, E>: JextractedGenericTypeBridge where O : Swift.Comparable, E : Swift.Error {
          public typealias SwiftType = MyValue<T, O, E>
        """,
        """
        return SwiftModule.f().dictionaryGetJNIValue(in: environment, keyBridge: _JNIBridge_MyID<Int, Bool>.self, valueBridge: _JNIBridge_MyValue<Int, Bool, Never>.self)
        """,
      ]
    )
  }

  @Test("JNI generates explicit bridges for variadic generic types")
  func generatesBridgeDeclarationForVariadicGenericType() throws {
    try assertOutput(
      input: """
        public struct VariadicBox<each T> {}
        public func f() -> [Int: VariadicBox<Int, String>] {}
        """,
      .jni,
      .swift,
      detectChunkByInitialLines: 1,
      expectedChunks: [
        """
        public struct _JNIBridge_VariadicBox<each T>: JextractedGenericTypeBridge {
          public typealias SwiftType = VariadicBox<repeat each T>
        """,
        """
        return SwiftModule.f().dictionaryGetJNIValue(in: environment, keyBridge: JavaBoxableBridge<Int>.self, valueBridge: _JNIBridge_VariadicBox<Int, String>.self)
        """,
      ]
    )
  }

  /// The bridge names its type in `SwiftType`, so it is no more visible than the type and the types around it.
  @Test
  func bridgeIsNoMoreVisibleThanItsType() throws {
    var config = Configuration()
    config.minimumInputAccessLevelMode = .internal

    try assertOutput(
      input: """
        struct ReefFish {}

        package struct PondFish {}

        package struct FishTank {
          public struct Filter {}
        }
        """,
      config: config,
      .jni,
      .swift,
      detectChunkByInitialLines: 1,
      expectedChunks: [
        """
        struct _JNIBridge_ReefFish: JextractedTypeBridge {
          typealias SwiftType = ReefFish

          static var javaClass: JNITypes.jclass {
            _JNI_ReefFish.javaClass
          }

          static var wrapMemoryAddressUnsafe: jmethodID {
            _JNI_ReefFish.wrapMemoryAddressUnsafe
          }
        }
        """,
        """
        package struct _JNIBridge_PondFish: JextractedTypeBridge {
          package typealias SwiftType = PondFish

          package static var javaClass: JNITypes.jclass {
            _JNI_PondFish.javaClass
          }

          package static var wrapMemoryAddressUnsafe: jmethodID {
            _JNI_PondFish.wrapMemoryAddressUnsafe
          }
        }
        """,
        """
        package struct _JNIBridge_FishTank_Filter: JextractedTypeBridge {
          package typealias SwiftType = FishTank.Filter

          package static var javaClass: JNITypes.jclass {
            _JNI_FishTank_Filter.javaClass
          }

          package static var wrapMemoryAddressUnsafe: jmethodID {
            _JNI_FishTank_Filter.wrapMemoryAddressUnsafe
          }
        }
        """,
      ]
    )
  }

  /// A module extending another module's type uses that module's cache, bridge and error conformance instead of
  /// declaring its own.
  @Test
  func extensionOfDependencyTypeOnlyPrintsItsMembers() throws {
    try assertOutput(
      input: """
        import DependencyLib

        extension Leg {
          public func label() -> String { "" }
        }

        extension LegError {
          public func label() -> String { "" }
        }
        """,
      .jni,
      .swift,
      swiftModuleName: "PrimaryLib",
      dependencySwiftSources: [
        "DependencyLib": """
        public struct Leg {}
        public struct LegError: Error {}
        """
      ],
      moduleJavaPackages: ["DependencyLib": "com.example.dep"],
      expectedChunks: [
        "func Java_com_example_swift_Leg__00024label__J(",
        "func Java_com_example_swift_LegError__00024label__J(",
      ],
      notExpectedChunks: [
        "enum _JNI_Leg",
        "struct _JNIBridge_Leg",
        "extension LegError: _JNIThrowableError",
      ]
    )
  }
}
