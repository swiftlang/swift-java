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
struct JNIProtocolTests {
  var config: Configuration {
    var config = Configuration()
    config.enableJavaCallbacks = true
    return config
  }

  let source = """
      public protocol SomeProtocol {
        public func method() {}
        public func withObject(c: SomeClass) -> SomeClass {}
      }

      public protocol B {}

      public class SomeClass: SomeProtocol {
        public func makeClass() -> SomeClass {}
      }

      public func takeProtocol(x: some SomeProtocol, y: any SomeProtocol)
      public func takeGeneric<S: SomeProtocol>(s: S)
      public func takeComposite(x: any SomeProtocol & B)
    """

  let protocolInheritanceSource = """
      public protocol ParentProtocol {
        public func parentMethod()
      }

      public protocol ChildProtocol: ParentProtocol {
        public func childMethod()
      }
    """

  let returnSource = """
      public protocol Greeter {
        public func greeting() -> String
        public var favoriteNumber: Int64 { get set }
      }

      public func makeGreeter() -> any Greeter
      public func makeOpaqueGreeter() -> some Greeter
    """

  let partialReturnSource = """
      public protocol Loader {
        public func load() -> Int64
        public static func make() -> Loader
      }

      public func makeLoader() -> any Loader
    """

  let protocolInheritanceReturnSource = """
      public protocol ParentProtocol {
        public func parentMethod()
      }

      public protocol ChildProtocol: ParentProtocol {
        public func childMethod()
      }

      public func makeChild() -> any ChildProtocol
    """

  private let inheritedOverloads = """
    public protocol Parent {
      func value(number: Int64) -> Int64
    }
    public protocol Child: Parent {
      func value(text: Int64) -> Int64
    }
    public struct Concrete: Child {
      public func value(number: Int64) -> Int64
      public func value(text: Int64) -> Int64
      public func value(other: Int64) -> Int64
    }
    public func makeChild() -> any Child
    """

  @Test
  func inheritedOverloads_java() throws {
    try assertOutput(
      input: inheritedOverloads,
      config: config,
      .jni,
      .java,
      detectChunkByInitialLines: 1,
      expectedChunks: [
        """
        public interface Parent extends SwiftDowncastable {
          ...
          public long value(long number);
        }
        """,
        """
        public interface Child extends Parent, SwiftDowncastable {
          ...
          public long valueText(long text);
        }
        """,
        "public long value(long number) {",
        "public long valueText(long text) {",
        "public long valueOther(long other) {",
      ],
      notExpectedChunks: [
        "valueNumber(",
        "value(long text)",
      ]
    )
  }

  @Test
  func inheritedOverloads_swift() throws {
    try assertOutput(
      input: inheritedOverloads,
      config: config,
      .jni,
      .swift,
      expectedChunks: [
        "Java_com_example_swift_ChildBox__00024value__JJJ",
        "Java_com_example_swift_ChildBox__00024valueText__JJJ",
        "Java_com_example_swift_Concrete__00024value__",
        "Java_com_example_swift_Concrete__00024valueText__",
        "Java_com_example_swift_Concrete__00024valueOther__",
        "_javaChildInterface.valueText(text)",
      ],
      notExpectedChunks: [
        "__00024valueNumber__"
      ]
    )
  }

  @Test
  func witnessInheritsSuffixWithoutLocalOverloads() throws {
    var config = Configuration()
    config.swiftModule = "SwiftModule"
    let analyzer = makeSwiftJavaAnalyzer(config: config)
    try analyzer.analyze(
      path: "/fake/Store.swift",
      text: """
        public protocol Lookup {
          func find(id: Int64) -> Int64
          func find(index: Int64) -> Int64
        }
        extension Lookup {
          public func find(index: Int64) -> Int64 { index }
        }
        public struct Store: Lookup {
          public func find(id: Int64) -> Int64 { id }
        }
        """
    )

    let names = JavaIdentifierFactory(analysis: analyzer.result)

    let lookup = try #require(analyzer.result.extractedTypes["Lookup"])
    #expect(lookup.methods.map(names.makeJavaMethodName) == ["findId", "findIndex"])

    let store = try #require(analyzer.result.extractedTypes["Store"])
    #expect(store.methods.map(names.makeJavaMethodName) == ["findId"])
  }

  @Test
  func generatesJavaInterface() throws {
    try assertOutput(
      input: source,
      config: config,
      .jni,
      .java,
      detectChunkByInitialLines: 1,
      expectedChunks: [
        """
        // Generated by jextract-swift
        // Swift module: SwiftModule

        package com.example.swift;

        import org.swift.swiftkit.core.*;
        import org.swift.swiftkit.core.util.*;
        """,
        """
        public interface SomeProtocol extends SwiftDowncastable {
          ...
          public void method();
          ...
          public SomeClass withObject(SomeClass c, SwiftArena swiftArena);
          ...
        }
        """,
      ]
    )
  }

  @Test
  func generatesJavaInterfaceWithInheritedProtocol() throws {
    try assertOutput(
      input: protocolInheritanceSource,
      config: config,
      .jni,
      .java,
      detectChunkByInitialLines: 1,
      expectedChunks: [
        """
        public interface ParentProtocol extends SwiftDowncastable {
          ...
          public void parentMethod();
          ...
        }
        """,
        """
        public interface ChildProtocol extends ParentProtocol, SwiftDowncastable {
          ...
          public void childMethod();
          ...
        }
        """,
      ]
    )
  }

  @Test
  func generatesJavaClassWithExtends() throws {
    try assertOutput(
      input: source,
      config: config,
      .jni,
      .java,
      detectChunkByInitialLines: 1,
      expectedChunks: [
        """
        public final class SomeClass implements JNISwiftInstance, SomeProtocol {
          ...
          public SomeClass makeClass(SwiftArena swiftArena) {
          ...
        }
        """
      ]
    )
  }

  @Test
  func takeProtocol_java() throws {
    try assertOutput(
      input: source,
      config: config,
      .jni,
      .java,
      detectChunkByInitialLines: 1,
      expectedChunks: [
        """
        public static <_T0 extends SomeProtocol, _T1 extends SomeProtocol> void takeProtocol(_T0 x, _T1 y) {
          SwiftModule.$takeProtocol(x, y);
        }
        """,
        """
        private static native void $takeProtocol(java.lang.Object x, java.lang.Object y);
        """,
      ]
    )
  }

  @Test
  func takeProtocol_swift() throws {
    try assertOutput(
      input: source,
      config: config,
      .jni,
      .swift,
      detectChunkByInitialLines: 1,
      expectedChunks: [
        """
        fileprivate final class _Java_SomeProtocol_Box: SwiftJavaSomeProtocolWrapper {
          let _javaSomeProtocolInterface: JavaSomeProtocol
          init(_javaSomeProtocolInterface: JavaSomeProtocol) {
            self._javaSomeProtocolInterface = _javaSomeProtocolInterface
          }
        }
        """,
        """
        @_cdecl("Java_com_example_swift_SwiftModule__00024takeProtocol__Ljava_lang_Object_2Ljava_lang_Object_2")
        public func Java_com_example_swift_SwiftModule__00024takeProtocol__Ljava_lang_Object_2Ljava_lang_Object_2(environment: JNIEnvironment!, thisClass: JNITypes.jclass, x: JNITypes.jobject?, y: JNITypes.jobject?) {
          let xswiftObject$: (any SomeProtocol)
          if environment.swiftInterface.IsInstanceOf(environment, x, _JNIMethodIDCache.JNISwiftInstance.class) != 0 {
            ...
            let xpointer$DynamicType$: Any.Type = unsafeBitCast(xpointer$TypeMetadataPointer$, to: Any.Type.self)
            guard let xpointer$RawPointer$ = UnsafeMutableRawPointer(bitPattern: Int(Int64(fromJNI: xpointer$, in: environment))) else {
              fatalError("xpointer$ memory address was null")
            }
            #if hasFeature(ImplicitOpenExistentials)
            let xpointer$Existential$ = xpointer$RawPointer$.load(as: xpointer$DynamicType$) as! (any SomeProtocol)
            #else
            func xpointer$DoLoad<Ty>(_ ty: Ty.Type) -> (any SomeProtocol) {
              xpointer$RawPointer$.load(as: ty) as! (any SomeProtocol)
            }
            let xpointer$Existential$ = _openExistential(xpointer$DynamicType$, do: xpointer$DoLoad)
            #endif
            xswiftObject$ = xpointer$Existential$
          }
          else {
            xswiftObject$ = _Java_SomeProtocol_Box(_javaSomeProtocolInterface: JavaSomeProtocol(javaThis: x!, environment: environment))
          }
          let yswiftObject$: (any SomeProtocol)
          if environment.swiftInterface.IsInstanceOf(environment, y, _JNIMethodIDCache.JNISwiftInstance.class) != 0 {
            ...
            yswiftObject$ = ypointer$Existential$
          }
          else {
            yswiftObject$ = _Java_SomeProtocol_Box(_javaSomeProtocolInterface: JavaSomeProtocol(javaThis: y!, environment: environment))
          }
          SwiftModule.takeProtocol(x: xswiftObject$, y: yswiftObject$)
        }
        """,
      ]
    )
  }

  @Test
  func takeGeneric_java() throws {
    try assertOutput(
      input: source,
      config: config,
      .jni,
      .java,
      detectChunkByInitialLines: 1,
      expectedChunks: [
        """
        public static <S extends SomeProtocol> void takeGeneric(S s) {
          SwiftModule.$takeGeneric(s);
        }
        """,
        """
        private static native void $takeGeneric(java.lang.Object s);
        """,
      ]
    )
  }

  @Test
  func takeGeneric_swift() throws {
    try assertOutput(
      input: source,
      config: config,
      .jni,
      .swift,
      detectChunkByInitialLines: 1,
      expectedChunks: [
        """
        fileprivate final class _Java_SomeProtocol_Box: SwiftJavaSomeProtocolWrapper {
          let _javaSomeProtocolInterface: JavaSomeProtocol
          init(_javaSomeProtocolInterface: JavaSomeProtocol) {
            self._javaSomeProtocolInterface = _javaSomeProtocolInterface
          }
        }
        """,
        """
        @_cdecl("Java_com_example_swift_SwiftModule__00024takeGeneric__Ljava_lang_Object_2")
        public func Java_com_example_swift_SwiftModule__00024takeGeneric__Ljava_lang_Object_2(environment: JNIEnvironment!, thisClass: JNITypes.jclass, s: JNITypes.jobject?) {
          let sswiftObject$: (any SomeProtocol)
          if environment.swiftInterface.IsInstanceOf(environment, s, _JNIMethodIDCache.JNISwiftInstance.class) != 0 {
            ...
            sswiftObject$ = spointer$Existential$
          }
          else {
            sswiftObject$ = _Java_SomeProtocol_Box(_javaSomeProtocolInterface: JavaSomeProtocol(javaThis: s!, environment: environment))
          }
          SwiftModule.takeGeneric(s: sswiftObject$)
        }
        """,
      ]
    )
  }

  @Test
  func takeComposite_java() throws {
    try assertOutput(
      input: source,
      config: config,
      .jni,
      .java,
      detectChunkByInitialLines: 1,
      expectedChunks: [
        """
        public static <_T0 extends SomeProtocol & B> void takeComposite(_T0 x) {
          SwiftModule.$takeComposite(x);
        }
        """,
        """
        private static native void $takeComposite(java.lang.Object x);
        """,
      ]
    )
  }

  @Test
  func takeComposite_swift() throws {
    try assertOutput(
      input: source,
      config: config,
      .jni,
      .swift,
      detectChunkByInitialLines: 1,
      expectedChunks: [
        """
        fileprivate final class _Java_SomeProtocol$B_Box: SwiftJavaSomeProtocolWrapper, SwiftJavaBWrapper {
          let _javaSomeProtocolInterface: JavaSomeProtocol
          let _javaBInterface: JavaB
          init(_javaSomeProtocolInterface: JavaSomeProtocol, _javaBInterface: JavaB) {
            self._javaSomeProtocolInterface = _javaSomeProtocolInterface
            self._javaBInterface = _javaBInterface
          }
        }
        """,
        """
        @_cdecl("Java_com_example_swift_SwiftModule__00024takeComposite__Ljava_lang_Object_2")
        public func Java_com_example_swift_SwiftModule__00024takeComposite__Ljava_lang_Object_2(environment: JNIEnvironment!, thisClass: JNITypes.jclass, x: JNITypes.jobject?) {
          let xswiftObject$: (any (SomeProtocol & B))
          if environment.swiftInterface.IsInstanceOf(environment, x, _JNIMethodIDCache.JNISwiftInstance.class) != 0 {
            let xpointer$ = environment.swiftInterface.CallLongMethodA(environment, x, _JNIMethodIDCache.JNISwiftInstance.memoryAddress, [])
            let xtypeMetadata$ = environment.swiftInterface.CallLongMethodA(environment, x, _JNIMethodIDCache.JNISwiftInstance.typeMetadataAddress, [])
            guard let xpointer$TypeMetadataPointer$ = UnsafeRawPointer(bitPattern: Int(Int64(fromJNI: xtypeMetadata$, in: environment))) else {
              fatalError("xtypeMetadata$ memory address was null")
            }
            let xpointer$DynamicType$: Any.Type = unsafeBitCast(xpointer$TypeMetadataPointer$, to: Any.Type.self)
            guard let xpointer$RawPointer$ = UnsafeMutableRawPointer(bitPattern: Int(Int64(fromJNI: xpointer$, in: environment))) else {
              fatalError("xpointer$ memory address was null")
            }
            #if hasFeature(ImplicitOpenExistentials)
            let xpointer$Existential$ = xpointer$RawPointer$.load(as: xpointer$DynamicType$) as! (any (SomeProtocol & B))
            #else
            func xpointer$DoLoad<Ty>(_ ty: Ty.Type) -> (any (SomeProtocol & B)) {
              xpointer$RawPointer$.load(as: ty) as! (any (SomeProtocol & B))
            }
            let xpointer$Existential$ = _openExistential(xpointer$DynamicType$, do: xpointer$DoLoad)
            #endif
            xswiftObject$ = xpointer$Existential$
          }
          else {
            xswiftObject$ = _Java_SomeProtocol$B_Box(_javaSomeProtocolInterface: JavaSomeProtocol(javaThis: x!, environment: environment), _javaBInterface: JavaB(javaThis: x!, environment: environment))
          }
          SwiftModule.takeComposite(x: xswiftObject$)
        }
        """,
      ]
    )
  }

  @Test
  func takeAsSetterNewValue() throws {
    let source = """
      public protocol Animal {
        public func bark()
      }

      public struct Owner {
        public var animal: any Animal
      }
      """

    try assertOutput(
      input: source,
      config: config,
      .jni,
      .java,
      detectChunkByInitialLines: 1,
      expectedChunks: [
        """
        public <_T0 extends Animal> void setAnimal(_T0 newValue) {
          Owner.$setAnimal(newValue, this.$memoryAddress());
        }
        """,
        """
        private static native void $setAnimal(java.lang.Object newValue, long selfPointer);
        """,
      ]
    )

    try assertOutput(
      input: source,
      config: config,
      .jni,
      .swift,
      detectChunkByInitialLines: 1,
      expectedChunks: [
        """
        fileprivate final class _Java_Animal_Box: SwiftJavaAnimalWrapper {
          ...
        }
        """,
        """
        @_cdecl("Java_com_example_swift_Owner__00024setAnimal__Ljava_lang_Object_2J")
        public func Java_com_example_swift_Owner__00024setAnimal__Ljava_lang_Object_2J(environment: JNIEnvironment!, thisClass: JNITypes.jclass, newValue: JNITypes.jobject?, selfPointer: jlong) {
        """,
        """
            newValueswiftObject$ = _Java_Animal_Box(_javaAnimalInterface: JavaAnimal(javaThis: newValue!, environment: environment))
        """,
      ]
    )
  }

  @Test
  func takeAsTuple() throws {
    let source = """
      public protocol Store {
        func value() -> Int64
      }
      public func take(pair: (any Store, some Store)) {}
      """

    try assertOutput(
      input: source,
      config: config,
      .jni,
      .swift,
      detectChunkByInitialLines: 1,
      expectedChunks: [
        "fileprivate final class _Java_Store_Box: SwiftJavaStoreWrapper {",
        "pair_0swiftObject$ = _Java_Store_Box(_javaStoreInterface: JavaStore(javaThis: pair_0!, environment: environment))",
        "pair_1swiftObject$ = _Java_Store_Box(_javaStoreInterface: JavaStore(javaThis: pair_1!, environment: environment))",
      ]
    )
  }

  @Test
  func takeAsOverloadedParameter() throws {
    let source = """
      public protocol Animal {
        func bark()
      }

      public struct Owner {
        public func take(first: any Animal) {}
        public func take(second: any Animal) {}
        public func take(second: any Animal, option: Bool) {}
      }
      """

    try assertOutput(
      input: source,
      config: config,
      .jni,
      .swift,
      detectChunkByInitialLines: 1,
      expectedChunks: [
        "fileprivate final class _Java_Animal_Box: SwiftJavaAnimalWrapper {",
        "firstswiftObject$ = _Java_Animal_Box(_javaAnimalInterface: JavaAnimal(javaThis: first!, environment: environment))",
        "secondswiftObject$ = _Java_Animal_Box(_javaAnimalInterface: JavaAnimal(javaThis: second!, environment: environment))",
      ]
    )
  }

  @Test
  func generatesProtocolWrappers() throws {
    try assertOutput(
      input: source,
      config: config,
      .jni,
      .swift,
      detectChunkByInitialLines: 1,
      expectedChunks: [
        """
        protocol SwiftJavaSomeProtocolWrapper: SomeProtocol {
          var _javaSomeProtocolInterface: JavaSomeProtocol { get }
        }
        """,
        """
        extension SwiftJavaSomeProtocolWrapper {
          public func method() {
            let environment$ = try! JavaVirtualMachine.shared().environment()
            try! environment$.withLocalFrame(capacity: 4) {
              _javaSomeProtocolInterface.method()
            }
          }
          public func withObject(c: SomeClass) -> SomeClass {
            let environment$ = try! JavaVirtualMachine.shared().environment()
            return try! environment$.withLocalFrame(capacity: 6) {
              let cClass = try! JavaClass<JavaSomeClass>(environment: JavaVirtualMachine.shared().environment())
              let cPointer = UnsafeMutablePointer<SomeClass>.allocate(capacity: 1)
              cPointer.initialize(to: c)
              guard let unwrapped$ = _javaSomeProtocolInterface.withObject(cClass.wrapMemoryAddressUnsafe(Int64(Int(bitPattern: cPointer))), JavaSwiftArena.defaultAutoArena) else {
                fatalError("Upcall to withObject unexpectedly returned nil")
              }
              let result$MemoryAddress$ = unwrapped$.as(JavaJNISwiftInstance.self)!.memoryAddress()
              let result$Pointer = UnsafeMutablePointer<SomeClass>(bitPattern: Int(result$MemoryAddress$))!
              return result$Pointer.pointee
            }
          }
        }
        """,
        """
        protocol SwiftJavaBWrapper: B {
          var _javaBInterface: JavaB { get }
        }
        """,
        """
        extension SwiftJavaBWrapper {
        }
        """,
      ]
    )
  }

  @Test
  func generatesProtocolWrappersWithInheritedProtocol() throws {
    try assertOutput(
      input: protocolInheritanceSource,
      config: config,
      .jni,
      .swift,
      detectChunkByInitialLines: 1,
      expectedChunks: [
        """
        protocol SwiftJavaParentProtocolWrapper: ParentProtocol {
          var _javaParentProtocolInterface: JavaParentProtocol { get }
        }
        """,
        """
        protocol SwiftJavaChildProtocolWrapper: ChildProtocol, SwiftJavaParentProtocolWrapper {
          var _javaChildProtocolInterface: JavaChildProtocol { get }
        }
        """,
        """
        extension SwiftJavaChildProtocolWrapper {
          var _javaParentProtocolInterface: JavaParentProtocol {
            _javaChildProtocolInterface
          }
          public func childMethod() {
            ...
          }
        }
        """,
      ]
    )
  }

  @Test
  func returnsExistentialProtocol_java() throws {
    try assertOutput(
      input: returnSource,
      config: config,
      .jni,
      .java,
      detectChunkByInitialLines: 1,
      expectedChunks: [
        """
        final class GreeterBox implements JNISwiftInstance, Greeter {
          ...
          public static GreeterBox wrapMemoryAddressUnsafe(long selfPointer, long selfTypePointer, SwiftArena swiftArena) {
            return new GreeterBox(selfPointer, selfTypePointer, swiftArena);
          }
        """,
        """
          public long $typeMetadataAddress() {
            return this.selfTypePointer;
          }
        """,
        """
          public java.lang.String greeting() {
            return GreeterBox.$greeting(this.$memoryAddress(), this.$typeMetadataAddress());
          }
          private static native java.lang.String $greeting(long selfPointer, long selfTypePointer);
        """,
        """
        public static Greeter makeGreeter(SwiftArena swiftArena) {
          org.swift.swiftkit.core._OutSwiftGenericInstance result = new org.swift.swiftkit.core._OutSwiftGenericInstance();
          SwiftModule.$makeGreeter(result);
          return GreeterBox.wrapMemoryAddressUnsafe(result.selfPointer, result.selfTypePointer, swiftArena);
        }
        private static native void $makeGreeter(org.swift.swiftkit.core._OutSwiftGenericInstance resultOut);
        """,
        """
        public static Greeter makeOpaqueGreeter(SwiftArena swiftArena) {
          org.swift.swiftkit.core._OutSwiftGenericInstance result = new org.swift.swiftkit.core._OutSwiftGenericInstance();
          SwiftModule.$makeOpaqueGreeter(result);
          return GreeterBox.wrapMemoryAddressUnsafe(result.selfPointer, result.selfTypePointer, swiftArena);
        }
        private static native void $makeOpaqueGreeter(org.swift.swiftkit.core._OutSwiftGenericInstance resultOut);
        """,
      ]
    )
  }

  @Test
  func returnsExistentialProtocol_swift() throws {
    try assertOutput(
      input: returnSource,
      config: config,
      .jni,
      .swift,
      detectChunkByInitialLines: 1,
      expectedChunks: [
        """
        @_cdecl("Java_com_example_swift_SwiftModule__00024makeGreeter__Lorg_swift_swiftkit_core__1OutSwiftGenericInstance_2")
        public func Java_com_example_swift_SwiftModule__00024makeGreeter__Lorg_swift_swiftkit_core__1OutSwiftGenericInstance_2(environment: JNIEnvironment!, thisClass: JNITypes.jclass, resultOut: JNITypes.jobject?) {
          let resultExistential$: (any Greeter) = SwiftModule.makeGreeter()
          ...
          do {
            let (selfPointerBits$, selfTypePointerBits$) = resultBoxed$
            environment.swiftInterface.SetLongField(environment, resultOut, _JNIMethodIDCache._OutSwiftGenericInstance.selfPointer, selfPointerBits$.getJNIValue(in: environment))
            environment.swiftInterface.SetLongField(environment, resultOut, _JNIMethodIDCache._OutSwiftGenericInstance.selfTypePointer, selfTypePointerBits$.getJNIValue(in: environment))
          }
        """,
        """
        @_cdecl("Java_com_example_swift_GreeterBox__00024greeting__JJ")
        public func Java_com_example_swift_GreeterBox__00024greeting__JJ(environment: JNIEnvironment!, thisClass: JNITypes.jclass, selfPointer: jlong, selfTypePointer: jlong) -> JNITypes.jstring? {
          guard let selfPointerTypeMetadataPointer$ = UnsafeRawPointer(bitPattern: Int(Int64(fromJNI: selfTypePointer, in: environment))) else {
            fatalError("selfTypePointer memory address was null")
          }
          let selfPointerDynamicType$: Any.Type = unsafeBitCast(selfPointerTypeMetadataPointer$, to: Any.Type.self)
          guard let selfPointerRawPointer$ = UnsafeMutableRawPointer(bitPattern: Int(Int64(fromJNI: selfPointer, in: environment))) else {
            fatalError("selfPointer memory address was null")
          }
          #if hasFeature(ImplicitOpenExistentials)
          let selfPointerExistential$ = selfPointerRawPointer$.load(as: selfPointerDynamicType$) as! (any Greeter)
          #else
          func selfPointerDoLoad<Ty>(_ ty: Ty.Type) -> (any Greeter) {
            selfPointerRawPointer$.load(as: ty) as! (any Greeter)
          }
          let selfPointerExistential$ = _openExistential(selfPointerDynamicType$, do: selfPointerDoLoad)
          #endif
          return selfPointerExistential$.greeting().getJNILocalRefValue(in: environment)
        }
        """,
      ]
    )
  }

  @Test
  func returnsExistentialProtocol_boxing_swift() throws {
    try assertOutput(
      input: returnSource,
      config: config,
      .jni,
      .swift,
      detectChunkByInitialLines: 2,
      expectedChunks: [
        """
        let resultExistential$: (any Greeter) = SwiftModule.makeGreeter()
        func resultBox$<T>(_ value: T) -> (Int64, Int64) {
          let pointer = UnsafeMutablePointer<T>.allocate(capacity: 1)
          pointer.initialize(to: value)
          let metadataPointer = unsafeBitCast(T.self, to: UnsafeRawPointer.self)
          return (Int64(Int(bitPattern: pointer)), Int64(Int(bitPattern: metadataPointer)))
        }
        #if hasFeature(ImplicitOpenExistentials)
        let resultBoxed$ = resultBox$(resultExistential$)
        #else
        let resultBoxed$ = _openExistential(resultExistential$, do: resultBox$)
        #endif
        """
      ],
      notExpectedChunks: [
        "UnsafeMutablePointer<type(of: value)>"
      ]
    )
  }

  @Test
  func existentialBoxPropertyAccessors_swift() throws {
    try assertOutput(
      input: returnSource,
      config: config,
      .jni,
      .swift,
      detectChunkByInitialLines: 1,
      expectedChunks: [
        """
        @_cdecl("Java_com_example_swift_GreeterBox__00024getFavoriteNumber__JJ")
        public func Java_com_example_swift_GreeterBox__00024getFavoriteNumber__JJ(environment: JNIEnvironment!, thisClass: JNITypes.jclass, selfPointer: jlong, selfTypePointer: jlong) -> jlong {
          ...
          return selfPointerExistential$.favoriteNumber.getJNILocalRefValue(in: environment)
        }
        """,
        """
        @_cdecl("Java_com_example_swift_GreeterBox__00024setFavoriteNumber__JJJ")
        public func Java_com_example_swift_GreeterBox__00024setFavoriteNumber__JJJ(environment: JNIEnvironment!, thisClass: JNITypes.jclass, newValue: jlong, selfPointer: jlong, selfTypePointer: jlong) {
          ...
          #if hasFeature(ImplicitOpenExistentials)
          var selfPointerExistential$: (any Greeter) = selfPointerRawPointer$.load(as: selfPointerDynamicType$) as! (any Greeter)
          selfPointerExistential$.favoriteNumber = Int64(fromJNI: newValue, in: environment)
          func selfPointerDoStore$<Ty>(_ value: Ty) {
            selfPointerRawPointer$.assumingMemoryBound(to: Ty.self).pointee = value
          }
          selfPointerDoStore$(selfPointerExistential$)
          #else
          func selfPointerDoSet$<Ty>(_ ty: Ty.Type) {
            let typed$ = selfPointerRawPointer$.assumingMemoryBound(to: Ty.self)
            var existential$: (any Greeter) = typed$.pointee as! (any Greeter)
            existential$.favoriteNumber = Int64(fromJNI: newValue, in: environment)
            typed$.pointee = existential$ as! Ty
          }
          _openExistential(selfPointerDynamicType$, do: selfPointerDoSet$)
          #endif
        }
        """,
      ]
    )
  }

  @Test
  func existentialBoxOmitsUnsupportedRequirement() throws {
    try assertOutput(
      input: partialReturnSource,
      config: config,
      .jni,
      .java,
      detectChunkByInitialLines: 1,
      expectedChunks: [
        """
        public interface Loader extends JNISwiftInstance, SwiftDowncastable {
          ...
          public long load();
          ...
        }
        """,
        """
        final class LoaderBox implements JNISwiftInstance, Loader {
          ...
          public long load() {
            return LoaderBox.$load(this.$memoryAddress(), this.$typeMetadataAddress());
          }
          private static native long $load(long selfPointer, long selfTypePointer);
        """,
      ],
      notExpectedChunks: [
        "// Loader.make",
        "$make(",
      ]
    )
  }

  @Test
  func returnsInheritedProtocol_java() throws {
    try assertOutput(
      input: protocolInheritanceReturnSource,
      config: config,
      .jni,
      .java,
      detectChunkByInitialLines: 1,
      expectedChunks: [
        """
        final class ChildProtocolBox implements JNISwiftInstance, ChildProtocol {
          ...
          public void childMethod() {
            ChildProtocolBox.$childMethod(this.$memoryAddress(), this.$typeMetadataAddress());
          }
          private static native void $childMethod(long selfPointer, long selfTypePointer);
        """,
        """
          public void parentMethod() {
            ChildProtocolBox.$parentMethod(this.$memoryAddress(), this.$typeMetadataAddress());
          }
          private static native void $parentMethod(long selfPointer, long selfTypePointer);
        """,
      ]
    )
  }

  @Test(
    "An unsupported async requirement disables Java callbacks but preserves box downcalls",
    arguments: [
      "mutating func reset() async",
      "func reset(_ value: inout Int64) async",
      "func reset(_ bytes: UnsafeRawBufferPointer) async",
      "func reset(_: UnsafeRawBufferPointer) async",
      "func reset(_: (Int64, (String, UnsafeMutableRawBufferPointer))) async",
    ]
  )
  func unsupportedAsyncRequirement(_ requirement: String) throws {
    let input = """
      public protocol Worker {
        \(requirement)
        func read() -> Int64
      }
      public protocol Child: Worker {}
      public protocol Grandchild: Child {}
      """
    try assertOutput(
      input: input,
      config: config,
      .jni,
      .swift,
      detectChunkByInitialLines: 1,
      expectedChunks: ["Worker", "Grandchild"].map { name in
        """
        @_cdecl("Java_com_example_swift_\(name)Box__00024read__JJ")
        ...
          return selfPointerExistential$.read().getJNILocalRefValue(in: environment)
        """
      },
      notExpectedChunks: ["SwiftJavaWorkerWrapper", "SwiftJavaChildWrapper", "SwiftJavaGrandchildWrapper", "__00024reset__"]
    )
    try assertOutput(
      input: input,
      config: config,
      .jni,
      .java,
      detectChunkByInitialLines: 1,
      expectedChunks: [
        """
        public interface Worker extends JNISwiftInstance, SwiftDowncastable {
          ...
          public long read();
        """
      ],
      notExpectedChunks: ["reset("]
    )
  }

  // ==== -----------------------------------------------------------------------
  // MARK: Unextracted protocols must not reach the `implements` clause

  @Test
  func excludedProtocolIsOmittedFromImplementsClause() throws {
    let source = """
      public protocol VisibleProtocol {
        public func visibleMethod()
      }

      public protocol HiddenProtocol {
        public func hiddenMethod()
      }

      public class Conformer: VisibleProtocol, HiddenProtocol {
        public func visibleMethod() {}
        public func hiddenMethod() {}
      }
      """

    var filtered = config
    filtered.swiftFilterExclude = ["HiddenProtocol"]

    try assertOutput(
      input: source,
      config: filtered,
      .jni,
      .java,
      detectChunkByInitialLines: 1,
      expectedChunks: [
        """
        public final class Conformer implements JNISwiftInstance, VisibleProtocol {
        """
      ],
      notExpectedChunks: [
        "HiddenProtocol"
      ]
    )
  }
}
