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

final class BasicWrapJavaTests: XCTestCase {

  func testWrapJavaFromCompiledJavaSource() async throws {
    let classpathURL = try await compileJava(
      """
      package com.example;

      class ExampleSimpleClass {}
      """
    )

    try assertWrapJavaOutput(
      javaClassNames: [
        "com.example.ExampleSimpleClass"
      ],
      classpath: [classpathURL],
      expectedChunks: [
        """
        import SwiftJava
        import SwiftJavaJNICore
        """,
        """
        @JavaClass("com.example.ExampleSimpleClass")
        open class ExampleSimpleClass: JavaObject {
        """,
      ]
    )
  }

  func testWrapJava_docs_signature() async throws {
    let classpathURL = try await compileJava(
      """
      package com.example;

      class ExampleSimpleClass {
        public void example(String name, int age) { }
      }
      """
    )

    try assertWrapJavaOutput(
      javaClassNames: [
        "com.example.ExampleSimpleClass"
      ],
      classpath: [classpathURL],
      expectedChunks: [
        """
        import SwiftJava
        import SwiftJavaJNICore
        """,
        """
          /// Java method `example`.
          ///
          /// ### Java method signature
          /// ```java
          /// public void com.example.ExampleSimpleClass.example(java.lang.String,int)
          /// ```
           @JavaMethod
           open func example(_ arg0: String, _ arg1: Int32)
        """,
      ]
    )
  }

  func test_wrapJava_doNotDupeImportNestedClassesFromSuperclassAutomatically() async throws {
    let classpathURL = try await compileJava(
      """
      package com.example;

      class SuperClass {
        class SuperNested {} 
      }

      class ExampleSimpleClass {
        class SimpleNested {} 
      }
      """
    )

    try assertWrapJavaOutput(
      javaClassNames: [
        "com.example.SuperClass",
        "com.example.SuperClass$SuperNested",
        "com.example.ExampleSimpleClass",
      ],
      classpath: [classpathURL],
      expectedChunks: [
        """
        @JavaClass("com.example.SuperClass")
        open class SuperClass: JavaObject {
        """,
        // FIXME: the mapping configuration could be used to nest this properly but today we don't automatically?
        """
        @JavaClass("com.example.SuperClass$SuperNested")
        open class SuperNested: JavaObject {
        """,
        """
        @JavaClass("com.example.SuperClass")
        open class SuperClass: JavaObject {
        """,
      ]
    )
  }

  // Test that static fields from superclasses are not duplicated in generated code.
  // This prevents duplicate serialVersionUID declarations when both a class and its
  // superclass declare the field. The subclass field "hides" the superclass field,
  // similar to how static methods work in Java.
  func test_wrapJava_noDuplicateStaticFieldsFromSuperclass() async throws {
    let classpathURL = try await compileJava(
      """
      package com.example;

      class SuperClass {
        public static final long serialVersionUID = 1L;
        public void init() throws Exception {}
      }

      class SubClass extends SuperClass {
        public static final long serialVersionUID = 2L;
      }
      """
    )

    try assertWrapJavaOutput(
      javaClassNames: [
        "com.example.SuperClass",
        "com.example.SubClass",
      ],
      classpath: [classpathURL],
      expectedChunks: [
        // SuperClass should have its static field
        """
        extension JavaClass<SuperClass> {
        @JavaStaticField(isFinal: true)
        public var serialVersionUID: Int64
        """,
        // SubClass should only have its own static field, not the superclass one
        """
        extension JavaClass<SubClass> {
        @JavaStaticField(isFinal: true)
        public var serialVersionUID: Int64
        """,
      ]
    )
  }

  // Test that static fields are not duplicated when both a Java interface and its
  // super-interface independently declare the same field name.
  //
  // Real-world case: java.security.PublicKey extends java.security.Key, and both
  // declare serialVersionUID. Class.getFields() returns both Field objects (with
  // different declaring classes), which previously caused two @JavaStaticField
  // declarations to be emitted in extension JavaClass<PublicKey>.
  //
  // Note: uses real JDK classes rather than compileJava() — the duplicate only
  // manifests with JDK bytecode; freshly compiled interfaces apply stricter
  // field-hiding rules that prevent getFields() from returning both fields.
  //
  // The closing `}` in the expected chunk is load-bearing: if there are two
  // serialVersionUID declarations the `}` would be preceded by the second field,
  // not the first, so the chunk would not match.
  func test_wrapJava_noDuplicateStaticFieldsFromSuperInterface() async throws {
    let classpathURL = try await compileJava("class Dummy {}")
    try assertWrapJavaOutput(
      javaClassNames: [
        "java.security.Key",
        "java.security.PublicKey",
      ],
      classpath: [classpathURL],
      expectedChunks: [
        // PublicKey should close its extension block right after one serialVersionUID.
        // A duplicate would insert a second field before the `}`, breaking this match.
        """
        extension JavaClass<PublicKey> {
        @available(*, deprecated)
        @JavaStaticField(isFinal: true)
        public var serialVersionUID: Int64
        }
        """
      ]
    )
  }

  // Test that Java methods named "init" get @JavaMethod("init") annotation.
  // Since "init" is a Swift keyword and gets escaped with backticks in the function name,
  // we explicitly specify the Java method name in the annotation.
  // See KeyAgreement.init() methods as a real-world example.
  func test_wrapJava_initMethodAnnotation() async throws {
    let classpathURL = try await compileJava(
      """
      package com.example;

      class TestClass {
        public void init(String arg) throws Exception {}
        public void init() throws Exception {}
      }
      """
    )

    try assertWrapJavaOutput(
      javaClassNames: [
        "com.example.TestClass"
      ],
      classpath: [classpathURL],
      expectedChunks: [
        """
        @JavaMethod("init")
        open func `init`(_ arg0: String) throws
        """,
        """
        @JavaMethod("init")
        open func `init`() throws
        """,
      ]
    )
  }

  func test_wrapJava_inheritFromBiFunction() async throws {
    let classpathURL = try await compileJava(
      """
      package com.example;

      import java.util.function.BiFunction;

      interface CallMe<ValueType> extends BiFunction<ValueType, ValueType, ValueType> {
        @Override
        ValueType apply(
            ValueType newest,
            ValueType oldest
        );
      }
      """
    )

    try assertWrapJavaOutput(
      javaClassNames: [
        "java.util.function.BiFunction",
        "com.example.CallMe",
      ],
      classpath: [classpathURL],
      expectedChunks: [
        """
        @JavaInterface("com.example.CallMe", extends: BiFunction<JavaObject, JavaObject, JavaObject>.self)
        public struct CallMe<CallMe_ValueType: AnyJavaObject> {
          public typealias ValueType = CallMe_ValueType

          /// Java method `apply`.
          ///
          /// ### Java method signature
          /// ```java
          /// public abstract ValueType com.example.CallMe.apply(ValueType,ValueType)
          /// ```
          @JavaMethod(typeErasedResult: "ValueType!")
            public func apply(_ arg0: ValueType?, _ arg1: ValueType?) -> ValueType!
          }
        """
      ]
    )
  }

  func test_wrapJava_escapedSwiftName() async throws {
    let classpathURL = try await compileJava(
      """
      package com.example;

      class MyClass {
        public long init;
        public static boolean $foo; 
        public void func() {}
        public static void $bar() {}
      }
      """
    )

    try assertWrapJavaOutput(
      javaClassNames: [
        "com.example.MyClass"
      ],
      classpath: [classpathURL],
      expectedChunks: [
        """
        @JavaField("init", isFinal: false)
        public var `init`: Int64
        """,
        """
        @JavaStaticField("$foo", isFinal: false)
        public var _foo: Bool
        """,
        """
        @JavaMethod("func")
        open func `func`()
        """,
        """
        @JavaStaticMethod("$bar")
        public func _bar()
        """,
      ]
    )
  }

  func testSpecializedOptionalMethodParameter() async throws {
    let classpathURL = try await compileJava(
      """
      package com.example;
      class Example {
        public java.util.OptionalLong arg0(java.util.OptionalLong value) { return value; }
      }
      """
    )

    try assertWrapJavaOutput(
      javaClassNames: ["java.util.OptionalLong", "com.example.Example"],
      classNameMappings: ["java.util.OptionalLong": "JavaOptionalLong"],
      classpath: [classpathURL],
      expectedChunks: [
        """
        @JavaMethod
        open func arg0(_ arg0: JavaOptionalLong?) -> JavaOptionalLong!
        """,
        """
        open func arg0Optional(_ arg0: Int64?) -> Int64? {
          Optional(javaOptional: self.arg0(arg0.toJavaOptional()))
        }
        """,
      ]
    )
  }

  func test_wrapJava_nativeMethodsProtocol() async throws {
    let classpathURL = try await compileJava(
      """
      package com.example;

      class NativeExample {
        native int instanceCall(int value);
        public static native void _release(long pointer);
        static native String staticCall(String[] args) throws Exception;
        static native java.util.OptionalInt optionalCall(int value);
      }
      """
    )

    try assertWrapJavaOutput(
      javaClassNames: [
        "java.lang.Exception",
        "java.util.OptionalInt",
        "com.example.NativeExample",
      ],
      classNameMappings: [
        "java.util.OptionalInt": "JavaOptionalInt"
      ],
      classpath: [classpathURL],
      swiftNativeImplementations: ["com.example.NativeExample"],
      expectedChunks: [
        """
        /// `@JavaMethod`.
        protocol NativeExampleNativeMethods {
        """,
        """
          /// native int com.example.NativeExample.instanceCall(int)
          /// ```
          func instanceCall(_ arg0: Int32) -> Int32
        """,
        """
          /// public static native void com.example.NativeExample._release(long)
          /// ```
          static func _release(_ arg0: Int64, environment: JNIEnvironment)
        """,
        """
          /// static native java.util.OptionalInt com.example.NativeExample.optionalCall(int)
          /// ```
          static func optionalCall(_ arg0: Int32, environment: JNIEnvironment) -> JavaOptionalInt?

          /// Java method `staticCall`.
        """,
        """
          static func staticCall(_ arg0: [String], environment: JNIEnvironment) throws -> String
        }
        """,
      ]
    )
  }

  func test_staticNativeMethodInGenericClass() async throws {
    let classes = try await compileJava(
      """
      package com.example;
      class Cache<T> {
        static native void clear();
        static native Cache shared();
        static native void store(Cache value);
        static native Cache[] all();
        static native void storeAll(Cache[] values);
      }
      """
    )
    try assertWrapJavaOutput(
      javaClassNames: ["com.example.Cache"],
      classpath: [classes],
      swiftNativeImplementations: ["com.example.Cache"],
      expectedChunks: [
        "protocol CacheNativeMethods {",
        "static func clear(environment: JNIEnvironment)",
        "static func shared(environment: JNIEnvironment) -> Cache<JavaObject>?",
        "static func store(_ arg0: Cache<JavaObject>?, environment: JNIEnvironment)",
        "static func all(environment: JNIEnvironment) -> [Cache<JavaObject>?]",
        "static func storeAll(_ arg0: [Cache<JavaObject>?], environment: JNIEnvironment)",
        #"#warning("Implement Cache.clear on a non-generic Swift type because @JavaImplementation cannot infer generic arguments for Cache")"#,
      ],
      unexpectedChunks: ["#error"]
    )
  }

  func test_staticNativeMethodInRenamedGenericClass() async throws {
    let classes = try await compileJava(
      """
      package com.example;
      class Registry<T> {
        static native int count();
      }
      """
    )
    try assertWrapJavaOutput(
      javaClassNames: ["com.example.Registry"],
      classNameMappings: ["com.example.Registry": "JavaRegistry"],
      classpath: [classes],
      swiftNativeImplementations: ["com.example.Registry"],
      expectedChunks: [
        "protocol JavaRegistryNativeMethods {",
        "static func count(environment: JNIEnvironment) -> Int32",
        #"#warning("Implement JavaRegistry.count on a non-generic Swift type because @JavaImplementation cannot infer generic arguments for JavaRegistry")"#,
      ],
      unexpectedChunks: ["#error"]
    )
  }

  func test_nestedStaticNativeMethodsProtocol() async throws {
    let classes = try await compileJava(
      """
      package com.example;
      class Outer<T> {
        public static class Inner {
          public static native void release();
        }
      }
      """
    )
    try assertWrapJavaOutput(
      javaClassNames: ["com.example.Outer", "com.example.Outer$Inner"],
      classNameMappings: ["com.example.Outer$Inner": "Outer.Inner"],
      classpath: [classes],
      swiftNativeImplementations: ["com.example.Outer$Inner"],
      expectedChunks: [
        "protocol Outer_InnerNativeMethods {",
        "static func release(environment: JNIEnvironment)",
        #"#warning("Implement Outer.Inner.release on a non-generic Swift type because @JavaImplementation cannot infer generic arguments for Outer")"#,
      ],
      unexpectedChunks: ["#error"]
    )
  }

  func test_staticNativeMethodWithTopLevelInnerMapping() async throws {
    let classes = try await compileJava(
      """
      package com.example;
      class Outer {
        static class Inner {}
      }
      class Box<T> {}
      class Store {
        static native void save(Outer.Inner value);
        static native Box<Outer.Inner> echo(Box<Outer.Inner> value);
      }
      """
    )
    try assertWrapJavaOutput(
      javaClassNames: ["com.example.Outer", "com.example.Outer$Inner", "com.example.Box", "com.example.Store"],
      classNameMappings: ["com.example.Outer$Inner": "JavaInner"],
      classpath: [classes],
      swiftNativeImplementations: ["com.example.Store"],
      expectedChunks: [
        "static func save(_ arg0: JavaInner?, environment: JNIEnvironment)",
        "static func echo(_ arg0: Box<JavaInner>?, environment: JNIEnvironment) -> Box<JavaInner>?",
      ]
    )
  }

  func test_staticNativeEnvironmentParameter() async throws {
    let classes = try await compileJavaWithParameterNames(
      """
      package com.example;
      class NativeConfig {
        static native void configure(String environment, int environment_);
        static native void inspect(int thisClass, int thisClass_);
      }
      """
    )
    try assertWrapJavaOutput(
      javaClassNames: ["com.example.NativeConfig"],
      classpath: [classes],
      swiftNativeImplementations: ["com.example.NativeConfig"],
      expectedChunks: [
        "static func configure(_ environment__: String, _ environment_: Int32, environment: JNIEnvironment)",
        "static func inspect(_ thisClass__: Int32, _ thisClass_: Int32, environment: JNIEnvironment)",
      ]
    )
  }

  func test_renamedStaticNativeMethod() async throws {
    let classes = try await compileJava(
      """
      package com.example;
      class NativeMap {
        static native int $size();
      }
      """
    )
    try assertWrapJavaOutput(
      javaClassNames: ["com.example.NativeMap"],
      classpath: [classes],
      swiftNativeImplementations: ["com.example.NativeMap"],
      expectedChunks: [
        """
          /// Use `@JavaMethod("$size")` on the Swift implementation.
          static func _size(environment: JNIEnvironment) -> Int32
        """
      ]
    )
  }

  func test_genericStaticNativeMethod() async throws {
    let classes = try await compileJava(
      """
      package com.example;
      class NativeEcho {
        static native <T> T echo(T value);
        static native <T> void process(T[][] values);
        static native <T> java.util.List<T[]>[] fetch();
      }
      """
    )
    try assertWrapJavaOutput(
      javaClassNames: ["com.example.NativeEcho"],
      classpath: [classes],
      swiftNativeImplementations: ["com.example.NativeEcho"],
      expectedChunks: [
        "#warning(\"Use erased Java types to implement generic static native method com.example.NativeEcho.echo\")",
        "#warning(\"Use erased Java types to implement generic static native method com.example.NativeEcho.process\")",
        "#warning(\"Use erased Java types to implement generic static native method com.example.NativeEcho.fetch\")",
      ],
      unexpectedChunks: ["#error"]
    )
  }

  func test_excludedStaticNativeOverloads() async throws {
    let classes = try await compileJava(
      """
      package com.example;
      class FilteredStore {
        public static native void save(int x);
        public static native void save(long x);
        private static native void load();
      }
      """
    )
    try assertWrapJavaOutput(
      javaClassNames: ["com.example.FilteredStore"],
      classpath: [classes],
      swiftNativeImplementations: ["com.example.FilteredStore"],
      javaFilterExclude: ["com.example.FilteredStore#save"],
      expectedChunks: ["static func load(environment: JNIEnvironment)"]
    )
  }

  func test_overloadedStaticNativeMethods() async throws {
    let classes = try await compileJava(
      """
      package com.example;
      class NativeStore {
        static native void save(int x);
        static native void save(long x);
      }
      """
    )
    try assertWrapJavaOutput(
      javaClassNames: ["com.example.NativeStore"],
      classpath: [classes],
      swiftNativeImplementations: ["com.example.NativeStore"],
      expectedChunks: [
        "#error(\"@JavaImplementation does not support overloaded native method com.example.NativeStore.save\")"
      ]
    )
  }
}
