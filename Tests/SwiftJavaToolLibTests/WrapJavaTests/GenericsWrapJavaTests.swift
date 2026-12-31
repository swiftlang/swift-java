//===----------------------------------------------------------------------===//
//
// This source file is part of the Swift.org open source project
//
// Copyright (c) 2024 Apple Inc. and the Swift.org project authors
// Licensed under Apache License v2.0
//
// See LICENSE.txt for license information
// See CONTRIBUTORS.txt for the list of Swift.org project authors
//
// SPDX-License-Identifier: Apache-2.0
//
//===----------------------------------------------------------------------===//

import JavaNet
import JavaUtilJar
import Subprocess
@_spi(Testing) import SwiftJava
import SwiftJavaConfigurationShared
import SwiftJavaShared
import SwiftJavaToolLib
import XCTest // NOTE: Workaround for https://github.com/swiftlang/swift-java/issues/43

final class GenericsWrapJavaTests: XCTestCase {

  func testWrapJavaGenericMethod_singleGeneric() async throws {
    let classpathURL = try await compileJava(
      """
      package com.example;

      class Item<T> { 
        final T value;
        Item(T item) {
          this.value = item;
        }
      }
      class Pair<First, Second> { }

      class ExampleSimpleClass {
        <KeyType> KeyType getGeneric(Item<KeyType> key) { return null; }
      }
      """
    )

    try assertWrapJavaOutput(
      javaClassNames: [
        "com.example.Item",
        "com.example.Pair",
        "com.example.ExampleSimpleClass",
      ],
      classpath: [classpathURL],
      expectedChunks: [
        """
        import SwiftJava
        import SwiftJavaJNICore
        """,
        """
        @JavaClass("com.example.Pair")
        open class Pair<Pair_First: AnyJavaObject, Pair_Second: AnyJavaObject>: JavaObject {
        """,
        """
        @JavaClass("com.example.ExampleSimpleClass")
        open class ExampleSimpleClass: JavaObject {
        """,
        """
        @JavaMethod(typeErasedResult: "KeyType!")
        open func getGeneric<KeyType: AnyJavaObject>(_ arg0: Item<KeyType>?) -> KeyType!
        """,
      ]
    )
  }

  // This is just a warning in Java, but a hard error in Swift, so we must 'prune' generic params
  func testWrapJavaGenericMethod_pruneNotUsedGenericParam() async throws {
    let classpathURL = try await compileJava(
      """
      package com.example;

      class Item<T> { 
        final T value;
        Item(T item) {
          this.value = item;
        }
      }
      class Pair<First, Second> { }

      final class ExampleSimpleClass {
        // use in return type
        <KeyType, NotUsedParam> KeyType getGeneric() { 
          return null;
        }
      }
      """
    )

    try assertWrapJavaOutput(
      javaClassNames: [
        "com.example.Item",
        "com.example.Pair",
        "com.example.ExampleSimpleClass",
      ],
      classpath: [classpathURL],
      expectedChunks: [
        """
        @JavaMethod(typeErasedResult: "KeyType!")
        open func getGeneric<KeyType: AnyJavaObject>() -> KeyType!
        """
      ]
    )
  }

  func testWrapJavaGenericMethod_multipleGenerics() async throws {
    let classpathURL = try await compileJava(
      """
      package com.example;

      class Item<T> { 
        final T value;
        Item(T item) {
          this.value = item;
        }
      }
      class Pair<First, Second> { }

      class ExampleSimpleClass {
        <KeyType, ValueType> Pair<KeyType, ValueType> getPair(String name, Item<KeyType> key, Item<ValueType> value) { return null; }
      }
      """
    )

    try assertWrapJavaOutput(
      javaClassNames: [
        "com.example.Item",
        "com.example.Pair",
        "com.example.ExampleSimpleClass",
      ],
      classpath: [classpathURL],
      expectedChunks: [
        """
        import SwiftJava
        import SwiftJavaJNICore
        """,
        """
        @JavaClass("com.example.Item")
        open class Item<Item_T: AnyJavaObject>: JavaObject {
          public typealias T = Item_T
        """,
        """
        @JavaClass("com.example.Pair")
        open class Pair<Pair_First: AnyJavaObject, Pair_Second: AnyJavaObject>: JavaObject {
          public typealias First = Pair_First

          public typealias Second = Pair_Second
        """,
        """
        @JavaClass("com.example.ExampleSimpleClass")
        open class ExampleSimpleClass: JavaObject {
        """,
        """
        @JavaMethod
        open func getPair<KeyType: AnyJavaObject, ValueType: AnyJavaObject>(_ arg0: String, _ arg1: Item<KeyType>?, _ arg2: Item<ValueType>?) -> Pair<KeyType, ValueType>!
        """,
      ]
    )
  }

  func test_Java2Swift_returnType_generic() async throws {
    let classpathURL = try await compileJava(
      """
      package com.example;

      // Mini decls in order to avoid warnings about some funcs we're not yet importing cleanly
      final class List<T> {}
      final class Map<T, U> {}
      final class Number {}

      class GenericClass<T> {
        public T getClassGeneric() { return null; }
        
        public <M> M getMethodGeneric() { return null; }

        public <M> Map<T, M> getMixedGeneric() { return null; }

        public <M> M[] getMethodGenericArray() { return null; }

        public String getNonGeneric() { return null; }

        public List<T> getParameterizedClassGeneric() { return null; }
        
        public List<? extends Number> getWildcard() { return null; }
        
        public T[] getGenericArray() { return null; }
      }
      """
    )

    try assertWrapJavaOutput(
      javaClassNames: [
        "com.example.Map",
        "com.example.List",
        "com.example.Number",
        "com.example.GenericClass",
      ],
      classpath: [classpathURL],
      expectedChunks: [
        """
        @JavaMethod(typeErasedResult: "T!")
        open func getClassGeneric() -> T!
        """,
        """
        @JavaMethod(typeErasedResult: "M!")
        open func getMethodGeneric<M: AnyJavaObject>() -> M!
        """,
        """
        @JavaMethod
        open func getMixedGeneric<M: AnyJavaObject>() -> Map<T, M>!
        """,
        """
        @JavaMethod
        open func getMethodGenericArray<M: AnyJavaObject>() -> [M?] 
        """,
        """
        @JavaMethod
        open func getNonGeneric() -> String
        """,
        """
        @JavaMethod
        open func getParameterizedClassGeneric() -> List<T>!
        """,
        """
        @JavaMethod
        open func getWildcard() -> List<Number>!
        """,
        """
        @JavaMethod
        open func getGenericArray() -> [T?]
        """,
      ]
    )
  }

  func test_Java2Swift_parameterTypes_generic() async throws {
    let classpathURL = try await compileJava(
      """
      package com.example;

      // Mini decls in order to avoid warnings about some funcs we're not yet importing cleanly
      final class List<T> {}
      final class Map<T, U> {}
      final class Number {}

      class GenericClass<T> {
        public void setClassGeneric(T v) { }
        
        public <M> void setMethodGeneric(M v) { }

        public <M> void setMixedGeneric(Map<T, M> v) { }

        public <M> void setMethodGenericArray(M[] v) { }

        public void setNonGeneric(String v) { }

        public void setParameterizedClassGeneric(List<T> v) { }
        
        public void setWildcard(List<? super Number> v) { }
        
        public void setGenericArray(T[] v) { }
      }
      """
    )

    try assertWrapJavaOutput(
      javaClassNames: [
        "com.example.Map",
        "com.example.List",
        "com.example.Number",
        "com.example.GenericClass",
      ],
      classpath: [classpathURL],
      expectedChunks: [
        """
        @JavaMethod
        open func setClassGeneric(_ arg0: T?)
        """,
        """
        @JavaMethod
        open func setMethodGeneric<M: AnyJavaObject>(_ arg0: M?)
        """,
        """
        @JavaMethod
        open func setMixedGeneric<M: AnyJavaObject>(_ arg0: Map<T, M>?)
        """,
        """
        @JavaMethod
        open func setMethodGenericArray<M: AnyJavaObject>(_ arg0: [M?]) 
        """,
        """
        @JavaMethod
        open func setNonGeneric(_ arg0: String)
        """,
        """
        @JavaMethod
        open func setParameterizedClassGeneric(_ arg0: List<T>?)
        """,
        """
        @JavaMethod
        open func setWildcard(_ arg0: List<JavaObject>?)
        """,
        """
        @JavaMethod
        open func setGenericArray(_ arg0: [T?])
        """,
      ]
    )
  }

  func testWrapJavaGenericSuperclass() async throws {
    return // FIXME: we need this

    let classpathURL = try await compileJava(
      """
      package com.example;

      class ByteArray {}
      class CompressingStore extends AbstractStore<ByteArray, byte[], byte[]> {}
      abstract class AbstractStore<K, V, T> {} // implements Store<K, V, T> {}
      // interface Store<K, V, T> {}

      """
    )

    try assertWrapJavaOutput(
      javaClassNames: [
        "com.example.ByteArray",
        // TODO: what if we visit in other order, does the wrap-java handle it
        // "com.example.Store",
        "com.example.AbstractStore",
        "com.example.CompressingStore",
      ],
      classpath: [classpathURL],
      expectedChunks: [
        """
        import SwiftJava
        import SwiftJavaJNICore
        """,
        """
        @JavaClass("com.example.ByteArray")
        open class ByteArray: JavaObject {
        """,
        """
        @JavaClass("com.example.CompressingStore")
        open class CompressingStore: AbstractStore<ByteArray, [UInt8], [UInt8]> {
        """,
      ]
    )
  }

  func test_wrapJava_genericMethodTypeErasure_returnType() async throws {
    let classpathURL = try await compileJava(
      """
      package com.example;

      final class Kappa<T> { 
        public T get() { return null; }
      }
      """
    )

    try assertWrapJavaOutput(
      javaClassNames: [
        "com.example.Kappa"
      ],
      classpath: [classpathURL],
      expectedChunks: [
        """
        import SwiftJava
        import SwiftJavaJNICore
        """,
        """
        @JavaClass("com.example.Kappa")
        open class Kappa<Kappa_T: AnyJavaObject>: JavaObject {
          public typealias T = Kappa_T
        """,
        """
          @JavaMethod(typeErasedResult: "T!")
          open func get() -> T!
        }
        """,
      ]
    )
  }

  func test_wrapJava_genericMethodTypeErasure_ofNullableOptional_staticMethods() async throws {
    let classpathURL = try await compileJava(
      """
      package com.example;

      final class Optional<T> {
        public static <T> Optional<T> ofNullable(T value) { return null; }
        
        public static <T> T nonNull(T value) { return null; }
      }
      """
    )

    try assertWrapJavaOutput(
      javaClassNames: [
        "com.example.Optional"
      ],
      classpath: [classpathURL],
      expectedChunks: [
        """
        @JavaClass("com.example.Optional")
        open class Optional<Optional_T: AnyJavaObject>: JavaObject {
          public typealias T = Optional_T
        """,
        """
        extension JavaClass {
        """,
        """
        @JavaStaticMethod
        public func ofNullable<T: AnyJavaObject>(_ arg0: T?) -> Optional<T>! where ObjectType == Optional<T>
        """,
        """
        @JavaStaticMethod(typeErasedResult: "T!")
        public func nonNull<T: AnyJavaObject>(_ arg0: T?) -> T! where ObjectType == Optional<T>
        """,
      ]
    )
  }

  func test_wrapJava_genericMethodTypeErasure_customInterface_staticMethods() async throws {
    let classpathURL = try await compileJava(
      """
      package com.example;

      interface MyInterface {}

      final class Public {
        public static <T extends MyInterface> void useInterface(T myInterface) {  }
      }
      """
    )

    try assertWrapJavaOutput(
      javaClassNames: [
        "com.example.MyInterface",
        "com.example.Public",
      ],
      classpath: [classpathURL],
      expectedChunks: [
        """
        @JavaInterface("com.example.MyInterface")
        public struct MyInterface {
        """,
        """
        @JavaClass("com.example.Public")
        open class Public: JavaObject {
        """,
        """
        extension JavaClass<Public> {
        """,
        """
        @JavaStaticMethod
        public func useInterface<T: AnyJavaObject>(_ arg0: T?)
        }
        """,
      ]
    )
  }

  // TODO: this should be improved some more, we need to generated a `: Map` on the Swift side
  func test_wrapJava_genericMethodTypeErasure_genericExtendsMap() async throws {
    let classpathURL = try await compileJava(
      """
      package com.example;

      final class Map<T, U> {}

      final class Something {
        public <M extends Map<String, String>> M putIn(M map) { return null; }
      }
      """
    )

    try assertWrapJavaOutput(
      javaClassNames: [
        "com.example.Map",
        "com.example.Something",
      ],
      classpath: [classpathURL],
      expectedChunks: [
        """
        @JavaClass("com.example.Something")
        open class Something: JavaObject {
        """,
        """
        @JavaMethod(typeErasedResult: "M!", typeErasedResultBound: Map<JavaObject, JavaObject>?.self)
        open func putIn<M: AnyJavaObject>(_ arg0: M?) -> M!
        """,
      ]
    )
  }

  func testWrapJavaGenericMethod_parameterizedParameterType() async throws {
    let classpathURL = try await compileJava(
      """
      package com.example;

      class Resolver<T> { }
      class Serializer<T> { }

      class Store {
        public <ValueType> Store 
        bootstrapStore(
            String name,
            Resolver<ValueType> resolver, 
            Serializer<ValueType> serializer
        ) { return null; }
      }
      """
    )

    try assertWrapJavaOutput(
      javaClassNames: [
        "com.example.Resolver",
        "com.example.Serializer",
        "com.example.Store",
      ],
      classpath: [classpathURL],
      expectedChunks: [
        """
        @JavaMethod
        open func bootstrapStore<ValueType: AnyJavaObject>(_ arg0: String, _ arg1: Resolver<ValueType>?, _ arg2: Serializer<ValueType>?) -> Store!
        """
      ]
    )
  }

  func testWrapJavaGenericSuperInterface() async throws {
    let classpathURL = try await compileJava(
      """
      package com.example;

      interface Collection<E> { }

      interface Set<E> extends Collection<E> { }
      """
    )

    try assertWrapJavaOutput(
      javaClassNames: [
        "com.example.Collection",
        "com.example.Set",
      ],
      classpath: [classpathURL],
      expectedChunks: [
        """
        @JavaInterface("com.example.Set", extends: Collection<JavaObject>.self)
        public struct Set<Set_E: AnyJavaObject> {
          public typealias E = Set_E
        """
      ]
    )
  }

  func testWrapJavaGenericSuperClass() async throws {
    let classpathURL = try await compileJava(
      """
      package com.example;

      class String {}
      abstract class AbstractMap<K, V> { }

      class StringKeyMap<V> extends AbstractMap<String, V> { }
      """
    )

    try assertWrapJavaOutput(
      javaClassNames: [
        "com.example.String",
        "com.example.AbstractMap",
        "com.example.StringKeyMap",
      ],
      classpath: [classpathURL],
      expectedChunks: [
        """
        @JavaClass("com.example.StringKeyMap")
        open class StringKeyMap<StringKeyMap_V: AnyJavaObject>: AbstractMap<String, StringKeyMap_V> {
          public typealias V = StringKeyMap_V
        """
      ]
    )
  }

  // https://github.com/swiftlang/swift-java/issues/194
  func testWrapJavaStaticNestedClassInGenericClass() async throws {
    let classpathURL = try await compileJava(
      """
      package com.example;

      class ImmutableCollection<E> {
        public static class Builder<E> { }
      }

      class ImmutableList<E> extends ImmutableCollection<E> {
        public static class Builder<E> extends ImmutableCollection.Builder<E> {
          public static <E> Builder<E> create() { return null; }
        }

        public static class Options {
          public static Options standard() { return null; }
        }

        public static class SortOptions extends Options { }

        public Options getOptions() { return null; }
        public void setOptions(Options[] options) { }
      }
      """
    )

    try assertWrapJavaOutput(
      javaClassNames: [
        "com.example.ImmutableCollection",
        "com.example.ImmutableCollection$Builder",
        "com.example.ImmutableList",
        "com.example.ImmutableList$Builder",
        "com.example.ImmutableList$Options",
        "com.example.ImmutableList$SortOptions",
        // Again, now that all of the classes it refers to are known
        "com.example.ImmutableList",
      ],
      classNameMappings: [
        "com.example.ImmutableCollection$Builder": "ImmutableCollection.Builder",
        "com.example.ImmutableList$Builder": "ImmutableList.Builder",
        "com.example.ImmutableList$Options": "ImmutableList.Options",
        "com.example.ImmutableList$SortOptions": "ImmutableList.SortOptions",
      ],
      classpath: [classpathURL],
      expectedChunks: [
        """
        extension ImmutableList {
          @JavaClass("com.example.ImmutableList$Builder")
          open class Builder<Builder_E: AnyJavaObject>: ImmutableCollection<JavaObject>.Builder<Builder_E> {
        """,
        """
        public func create<E: AnyJavaObject>() -> ImmutableList<JavaObject>.Builder<E>! where ObjectType == ImmutableList<JavaObject>.Builder<E>
        """,
        """
        extension JavaClass<ImmutableList<JavaObject>.Options> {
        """,
        """
        public func standard() -> ImmutableList<JavaObject>.Options!
        """,
        """
        extension ImmutableList {
          @JavaClass("com.example.ImmutableList$SortOptions")
          open class SortOptions: ImmutableList<JavaObject>.Options {
        """,
        """
        open func getOptions() -> ImmutableList<JavaObject>.Options!
        """,
        """
        open func setOptions(_ arg0: [ImmutableList<JavaObject>.Options?])
        """,
      ]
    )
  }

  func testWrapJavaInnerClassInGenericClass() async throws {
    let classpathURL = try await compileJava(
      """
      package com.example;

      class Outer<T> {
        public class Inner { }
        public class SubInner extends Inner { }
        public class Derived<U> extends Outer<U>.Inner {
          public Derived(Outer<U> outer) { outer.super(); }
        }
      }
      """
    )

    try assertWrapJavaOutput(
      javaClassNames: [
        "com.example.Outer",
        "com.example.Outer$Inner",
        "com.example.Outer$SubInner",
        "com.example.Outer$Derived",
      ],
      classNameMappings: [
        "com.example.Outer$Inner": "Outer.Inner",
        "com.example.Outer$SubInner": "Outer.SubInner",
        "com.example.Outer$Derived": "Outer.Derived",
      ],
      classpath: [classpathURL],
      expectedChunks: [
        """
        extension Outer {
          @JavaClass("com.example.Outer$SubInner")
          open class SubInner: Outer<T>.Inner {
        """,
        """
        open class Derived<Derived_U: AnyJavaObject>: Outer<Derived_U>.Inner {
        """
      ]
    )
  }

  func testWrapJavaInnerSuperclassWithMultipleOwnerBounds() async throws {
    let classpathURL = try await compileJava(
      """
      package com.example;

      class Outer<T extends Number & Comparable<T>> {
        public class Inner { }
        public class SubInner extends Inner { }
      }
      """
    )

    try assertWrapJavaOutput(
      javaClassNames: ["com.example.Outer", "com.example.Outer$Inner", "com.example.Outer$SubInner"],
      classNameMappings: [
        "com.example.Outer$Inner": "Outer.Inner",
        "com.example.Outer$SubInner": "Outer.SubInner",
      ],
      classpath: [classpathURL],
      expectedChunks: ["open class SubInner: Outer<T>.Inner {"]
    )
  }

  func testWrapJavaInnerSuperclassWithTopLevelOwnerMapping() async throws {
    let classpathURL = try await compileJava(
      """
      package com.example;

      class Container {
        public static class Outer<T> {
          public class Inner { }
          public class SubInner extends Inner { }
        }
      }
      """
    )

    try assertWrapJavaOutput(
      javaClassNames: [
        "com.example.Container",
        "com.example.Container$Outer",
        "com.example.Container$Outer$Inner",
        "com.example.Container$Outer$SubInner",
      ],
      classNameMappings: [
        "com.example.Container$Outer": "FlatOuter",
        "com.example.Container$Outer$Inner": "FlatOuter.Inner",
        "com.example.Container$Outer$SubInner": "FlatOuter.SubInner",
      ],
      classpath: [classpathURL],
      expectedChunks: ["open class SubInner: FlatOuter<T>.Inner {"]
    )
  }

  func testWrapJavaInnerSuperclassWithUnchangedTopLevelOwnerName() async throws {
    let classpathURL = try await compileJava(
      """
      package com.example;

      class Container<T> {
        public class Outer<U> {
          public class Inner { }
          public class SubInner extends Inner { }
        }
      }
      """
    )

    try assertWrapJavaOutput(
      javaClassNames: [
        "com.example.Container",
        "com.example.Container$Outer",
        "com.example.Container$Outer$Inner",
        "com.example.Container$Outer$SubInner",
      ],
      classNameMappings: [
        "com.example.Container$Outer": "Outer",
        "com.example.Container$Outer$Inner": "Outer.Inner",
        "com.example.Container$Outer$SubInner": "Outer.SubInner",
      ],
      classpath: [classpathURL],
      expectedChunks: ["open class SubInner: Outer<U>.Inner {"]
    )
  }

  func testWrapJavaNestedClassMappedToTopLevelSwiftType() async throws {
    let classpathURL = try await compileJava(
      """
      package com.example;

      class Outer<T> {
        public static class Options { }
        public class Inner { }
        public class SubInner extends Inner { }
        public Options getOptions() { return null; }
      }
      """
    )

    try assertWrapJavaOutput(
      javaClassNames: [
        "com.example.Outer$Options",
        "com.example.Outer$Inner",
        "com.example.Outer$SubInner",
        "com.example.Outer",
      ],
      classNameMappings: [
        "com.example.Outer$Options": "OuterOptions",
        "com.example.Outer$Inner": "OuterInner",
        "com.example.Outer$SubInner": "OuterSubInner",
      ],
      classpath: [classpathURL],
      expectedChunks: [
        """
        open func getOptions() -> OuterOptions!
        """,
        """
        open class OuterSubInner: OuterInner {
        """,
      ]
    )
  }
}
