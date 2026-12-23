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

/// Arrays of arrays of wrapped Swift types cross as `long[][]` of memory addresses.
@Suite
struct JNINestedObjectArrayTests {
  let source =
    """
    public struct Item {}

    public func sections(_ items: [Item]) -> [[Item]] { [items] }
    public func count(_ sections: [[Item]]) -> Int { sections.count }
    """

  @Test
  func javaBindings() throws {
    try assertOutput(
      input: source,
      .jni,
      .java,
      detectChunkByInitialLines: 1,
      expectedChunks: [
        """
        public static Item[][] sections(Item[] items, SwiftArena swiftArena) {
          return Arrays.stream(SwiftModule.$sections(Arrays.stream(java.util.Objects.requireNonNull(items, "items must not be null")).mapToLong(Item::$memoryAddress).toArray())).map((row$0) -> {
            return Arrays.stream(row$0).mapToObj((pointer$1) -> {
              return Item.wrapMemoryAddressUnsafe(pointer$1, swiftArena);
            }
            ).toArray(Item[]::new);
          }
          ).toArray(Item[][]::new);
        }
        private static native long[][] $sections(long[] items);
        """,
        """
        public static long count(Item[][] sections) {
          return SwiftModule.$count(Arrays.stream(java.util.Objects.requireNonNull(sections, "sections must not be null")).map((row$0) -> {
            return Arrays.stream(java.util.Objects.requireNonNull(row$0, "sections must not be null")).mapToLong(Item::$memoryAddress).toArray();
          }
          ).toArray(long[][]::new));
        }
        private static native long $count(long[][] sections);
        """,
      ]
    )
  }

  /// Each nested lambda gets its own parameter name: Java rejects one that shadows an enclosing lambda's.
  @Test
  func threeLevels() throws {
    try assertOutput(
      input: """
        public struct Item {}

        public func cube(_ cube: [[[Item]]]) -> [[[Item]]] { cube }
        """,
      .jni,
      .java,
      detectChunkByInitialLines: 1,
      expectedChunks: [
        """
        public static Item[][][] cube(Item[][][] cube, SwiftArena swiftArena) {
          return Arrays.stream(SwiftModule.$cube(Arrays.stream(java.util.Objects.requireNonNull(cube, "cube must not be null")).map((row$0) -> {
            return Arrays.stream(java.util.Objects.requireNonNull(row$0, "cube must not be null")).map((row$1) -> {
              return Arrays.stream(java.util.Objects.requireNonNull(row$1, "cube must not be null")).mapToLong(Item::$memoryAddress).toArray();
            }
            ).toArray(long[][]::new);
          }
          ).toArray(long[][][]::new))).map((row$0) -> {
            return Arrays.stream(row$0).map((row$1) -> {
              return Arrays.stream(row$1).mapToObj((pointer$2) -> {
                return Item.wrapMemoryAddressUnsafe(pointer$2, swiftArena);
              }
              ).toArray(Item[]::new);
            }
            ).toArray(Item[][]::new);
          }
          ).toArray(Item[][][]::new);
        }
        private static native long[][][] $cube(long[][][] cube);
        """
      ]
    )
  }

  /// The row arrays are created erased, like a one-dimensional array of a generic type.
  /// The elements are wrapped like in a one-dimensional array, which isn't what this tests.
  @Test
  func genericElements() throws {
    try assertOutput(
      input: """
        public struct Box<Element> {}

        public func boxes() -> [[Box<Int64>]] { [] }
        """,
      .jni,
      .java,
      detectChunkByInitialLines: 1,
      expectedChunks: [
        """
        public static Box<java.lang.Long>[][] boxes(SwiftArena swiftArena) {
          return Arrays.stream(SwiftModule.$boxes()).map((row$0) -> {
          ...
          ).toArray(Box[][]::new);
        }
        private static native long[][] $boxes();
        """
      ],
      notExpectedChunks: [
        "Box<java.lang.Long>[][]::new"
      ]
    )
  }

  /// The lambdas' parameters can't clash with the method's own, which are named after Swift parameters.
  @Test
  func lambdaParametersDoNotClashWithMethodParameters() throws {
    try assertOutput(
      input: """
        public struct Item {}

        public func items(pointer: Int64) -> [Item] { [] }
        public func grid(row: [[Item]]) -> [[Item]] { row }
        """,
      .jni,
      .java,
      detectChunkByInitialLines: 1,
      expectedChunks: [
        """
        public static Item[] items(long pointer, SwiftArena swiftArena) {
          return Arrays.stream(SwiftModule.$items(pointer)).mapToObj((pointer$0) -> {
            return Item.wrapMemoryAddressUnsafe(pointer$0, swiftArena);
          }
          ).toArray(Item[]::new);
        }
        """,
        """
        public static Item[][] grid(Item[][] row, SwiftArena swiftArena) {
          return Arrays.stream(SwiftModule.$grid(Arrays.stream(java.util.Objects.requireNonNull(row, "row must not be null")).map((row$0) -> {
            return Arrays.stream(java.util.Objects.requireNonNull(row$0, "row must not be null")).mapToLong(Item::$memoryAddress).toArray();
          }
          ).toArray(long[][]::new))).map((row$0) -> {
            return Arrays.stream(row$0).mapToObj((pointer$1) -> {
              return Item.wrapMemoryAddressUnsafe(pointer$1, swiftArena);
            }
            ).toArray(Item[]::new);
          }
          ).toArray(Item[][]::new);
        }
        """,
      ]
    )
  }

  @Test
  func swiftThunks() throws {
    try assertOutput(
      input: source,
      .jni,
      .swift,
      detectChunkByInitialLines: 1,
      expectedChunks: [
        #"""
        @_cdecl("Java_com_example_swift_SwiftModule__00024sections___3J")
        public func Java_com_example_swift_SwiftModule__00024sections___3J(environment: JNIEnvironment!, thisClass: JNITypes.jclass, items: JNITypes.jlongArray?) -> JNITypes.jobjectArray? {
          return SwiftModule.sections([Int64](fromJNI: items, in: environment).map( { (pointer$) in
            assert(pointer$ != 0, "pointer$ memory address was null")
            let pointer$Bits$ = Int(pointer$)
            let pointer$$ = UnsafeMutablePointer<Item>(bitPattern: pointer$Bits$)
            guard let pointer$$ else {
              fatalError("pointer$ memory address was null in call to \(#function)!")
            }
            return pointer$$.pointee
          }
          )).map( { (object2$) in
            return object2$.map( { (object1$) in
              let object1$$value: Item = object1$
              let object1$$ = UnsafeMutablePointer<Item>.allocate(capacity: 1)
              object1$$.initialize(to: object1$$value)
              let object1$Bits$ = Int64(Int(bitPattern: object1$$))
              return object1$Bits$
            }
            )
          }
          ).getJNILocalRefValue(in: environment)
        }
        """#,
        #"""
        @_cdecl("Java_com_example_swift_SwiftModule__00024count___3_3J")
        public func Java_com_example_swift_SwiftModule__00024count___3_3J(environment: JNIEnvironment!, thisClass: JNITypes.jclass, sections: JNITypes.jobjectArray?) -> jlong {
          return Int64(SwiftModule.count([[Int64]](fromJNI: sections, in: environment).map( { (pointer2$) in
            return pointer2$.map( { (pointer1$) in
              assert(pointer1$ != 0, "pointer1$ memory address was null")
              let pointer1$Bits$ = Int(pointer1$)
              let pointer1$$ = UnsafeMutablePointer<Item>(bitPattern: pointer1$Bits$)
              guard let pointer1$$ else {
                fatalError("pointer1$ memory address was null in call to \(#function)!")
              }
              return pointer1$$.pointee
            }
            )
          }
          ))).getJNILocalRefValue(in: environment)
        }
        """#,
      ]
    )
  }
}
