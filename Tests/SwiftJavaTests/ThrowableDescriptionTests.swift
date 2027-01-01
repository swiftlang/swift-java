//===----------------------------------------------------------------------===//
//
// This source file is part of the Swift.org open source project
//
// Copyright (c) 2027 Apple Inc. and the Swift.org project authors
// Licensed under Apache License v2.0
//
// See LICENSE.txt for license information
// See CONTRIBUTORS.txt for the list of Swift.org project authors
//
// SPDX-License-Identifier: Apache-2.0
//
//===----------------------------------------------------------------------===//

import Foundation
import SwiftJava
import XCTest // NOTE: Workaround for https://github.com/swiftlang/swift-java/issues/43

class ThrowableDescriptionTests: XCTestCase {
  private static let fixtureSource = """
    public class ExplodingThrowable extends RuntimeException {
      private final String mode;

      public ExplodingThrowable(String mode) {
        super("boom");
        this.mode = mode;
      }

      @Override
      public String getMessage() {
        if ("getMessage-throws".equals(mode)) {
          throw new RuntimeException("getMessage exploded");
        }
        return super.getMessage();
      }

      @Override
      public String toString() {
        switch (mode) {
          case "toString-throws-runtime":
            throw new RuntimeException("toString exploded");
          case "toString-throws-self":
            throw this;
          case "toString-returns-null":
            return null;
          case "toString-returns-empty":
            return "";
          case "toString-returns-unicode":
            return "boom \\uD83D\\uDCA5";
          default:
            return super.toString();
        }
      }

      public static Throwable make(String mode) {
        return new ExplodingThrowable(mode);
      }
    }
    """

  private static var compiledDir: URL?
  private static var fixtureClass: JavaClass<JavaObject>?

  override class func tearDown() {
    if let dir = compiledDir {
      try? FileManager.default.removeItem(at: dir)
    }
    compiledDir = nil
    fixtureClass = nil
    super.tearDown()
  }

  private func loadExplodingThrowableClass(in environment: JNIEnvironment) throws -> JavaClass<JavaObject> {
    if let cached = Self.fixtureClass {
      return cached
    }

    let dir = FileManager.default.temporaryDirectory
      .appendingPathComponent("SwiftJavaThrowableDescriptionTests-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    let sourceURL = dir.appendingPathComponent("ExplodingThrowable.java")
    try Self.fixtureSource.write(to: sourceURL, atomically: true, encoding: .utf8)

    let javac = ProcessInfo.processInfo.environment["JAVA_HOME"].map { "\($0)/bin/javac" } ?? "/usr/bin/javac"
    let process = Process()
    process.executableURL = URL(fileURLWithPath: javac)
    process.arguments = [sourceURL.path]
    let stderrPipe = Pipe()
    process.standardError = stderrPipe
    try process.run()
    process.waitUntilExit()
    guard process.terminationStatus == 0 else {
      let stderrData = stderrPipe.fileHandleForReading.readDataToEndOfFile()
      let stderr = String(data: stderrData, encoding: .utf8) ?? ""
      throw NSError(
        domain: "ThrowableDescriptionTests",
        code: Int(process.terminationStatus),
        userInfo: [NSLocalizedDescriptionKey: "javac failed: \(stderr)"]
      )
    }
    Self.compiledDir = dir

    // Load the compiled class via URLClassLoader so tests work regardless of the
    // classpath used when the shared JVM was first initialized.
    let fileClass = try XCTUnwrap(environment.interface.FindClass(environment, "java/io/File"))
    defer { environment.deleteLocalRef(fileClass) }
    let fileInit = try XCTUnwrap(
      environment.interface.GetMethodID(environment, fileClass, "<init>", "(Ljava/lang/String;)V")
    )
    let pathStr = dir.path.getJNIValue(in: environment)
    defer { environment.deleteLocalRef(pathStr) }
    var pathArgs = [jvalue(l: pathStr)]
    let fileObj = try XCTUnwrap(environment.interface.NewObjectA(environment, fileClass, fileInit, &pathArgs))
    XCTAssertEqual(environment.interface.ExceptionCheck(environment), 0)
    defer { environment.deleteLocalRef(fileObj) }

    let toURI = try XCTUnwrap(environment.interface.GetMethodID(environment, fileClass, "toURI", "()Ljava/net/URI;"))
    let uriObj = try XCTUnwrap(environment.interface.CallObjectMethodA(environment, fileObj, toURI, nil))
    XCTAssertEqual(environment.interface.ExceptionCheck(environment), 0)
    defer { environment.deleteLocalRef(uriObj) }

    let uriClass = try XCTUnwrap(environment.interface.GetObjectClass(environment, uriObj))
    defer { environment.deleteLocalRef(uriClass) }
    let toURL = try XCTUnwrap(environment.interface.GetMethodID(environment, uriClass, "toURL", "()Ljava/net/URL;"))
    let urlObj = try XCTUnwrap(environment.interface.CallObjectMethodA(environment, uriObj, toURL, nil))
    XCTAssertEqual(environment.interface.ExceptionCheck(environment), 0)
    defer { environment.deleteLocalRef(urlObj) }

    let urlClass = try XCTUnwrap(environment.interface.FindClass(environment, "java/net/URL"))
    defer { environment.deleteLocalRef(urlClass) }
    let urlArray = try XCTUnwrap(environment.interface.NewObjectArray(environment, 1, urlClass, urlObj))
    XCTAssertEqual(environment.interface.ExceptionCheck(environment), 0)
    defer { environment.deleteLocalRef(urlArray) }

    let loaderClass = try XCTUnwrap(environment.interface.FindClass(environment, "java/net/URLClassLoader"))
    defer { environment.deleteLocalRef(loaderClass) }
    let newInstance = try XCTUnwrap(
      environment.interface.GetStaticMethodID(
        environment,
        loaderClass,
        "newInstance",
        "([Ljava/net/URL;)Ljava/net/URLClassLoader;"
      )
    )
    var loaderArgs = [jvalue(l: urlArray)]
    let loader = try XCTUnwrap(
      environment.interface.CallStaticObjectMethodA(environment, loaderClass, newInstance, &loaderArgs)
    )
    XCTAssertEqual(environment.interface.ExceptionCheck(environment), 0)
    defer { environment.deleteLocalRef(loader) }

    let loadClass = try XCTUnwrap(
      environment.interface.GetMethodID(environment, loaderClass, "loadClass", "(Ljava/lang/String;)Ljava/lang/Class;")
    )
    let classNameStr = "ExplodingThrowable".getJNIValue(in: environment)
    defer { environment.deleteLocalRef(classNameStr) }
    var loadArgs = [jvalue(l: classNameStr)]
    let loadedClassRef = try XCTUnwrap(
      environment.interface.CallObjectMethodA(environment, loader, loadClass, &loadArgs)
    )
    XCTAssertEqual(environment.interface.ExceptionCheck(environment), 0)
    // JavaObjectHolder promotes the local ref to a global ref and deletes it.
    let wrapped = JavaClass<JavaObject>(javaThis: loadedClassRef, environment: environment)
    Self.fixtureClass = wrapped
    return wrapped
  }

  private func makeFixture(mode: String, in environment: JNIEnvironment) throws -> Throwable {
    let cls = try loadExplodingThrowableClass(in: environment)
    let makeMethod = try XCTUnwrap(
      environment.interface.GetStaticMethodID(
        environment,
        cls.javaThis,
        "make",
        "(Ljava/lang/String;)Ljava/lang/Throwable;"
      )
    )
    let modeStr = mode.getJNIValue(in: environment)
    defer { environment.deleteLocalRef(modeStr) }
    var args = [jvalue(l: modeStr)]
    let raw = try XCTUnwrap(environment.interface.CallStaticObjectMethodA(environment, cls.javaThis, makeMethod, &args))
    XCTAssertEqual(environment.interface.ExceptionCheck(environment), 0)
    // JavaObjectHolder promotes the local ref to a global ref and deletes it.
    return Throwable(javaThis: raw, environment: environment)
  }

  func testNormalThrowableDescription() throws {
    let environment = try jvm.environment()

    let withMessage = Throwable("hello", environment: environment)
    XCTAssertEqual(withMessage.description, "java.lang.Throwable: hello")
    XCTAssertEqual(String(describing: withMessage), "java.lang.Throwable: hello")
    XCTAssertEqual(String(reflecting: withMessage), "java.lang.Throwable: hello")
    XCTAssertEqual("\(withMessage)", "java.lang.Throwable: hello")
    XCTAssertEqual(environment.interface.ExceptionCheck(environment), 0)

    let withoutMessage = Throwable(environment: environment)
    XCTAssertEqual(withoutMessage.description, "java.lang.Throwable")
    XCTAssertEqual(String(describing: withoutMessage), "java.lang.Throwable")
    XCTAssertEqual(environment.interface.ExceptionCheck(environment), 0)
  }

  func testToStringThrowsRuntimeException() throws {
    let environment = try jvm.environment()
    let throwable = try makeFixture(mode: "toString-throws-runtime", in: environment)

    XCTAssertEqual(throwable.description, "ExplodingThrowable (failed to format description)")
    XCTAssertEqual(String(describing: throwable), "ExplodingThrowable (failed to format description)")
    XCTAssertEqual(String(reflecting: throwable), "ExplodingThrowable (failed to format description)")
    XCTAssertEqual("\(throwable)", "ExplodingThrowable (failed to format description)")
    XCTAssertEqual(environment.interface.ExceptionCheck(environment), 0)
  }

  func testToStringThrowsSelf() throws {
    let environment = try jvm.environment()
    let throwable = try makeFixture(mode: "toString-throws-self", in: environment)

    XCTAssertEqual(throwable.description, "ExplodingThrowable (failed to format description)")
    XCTAssertEqual(String(describing: throwable), "ExplodingThrowable (failed to format description)")
    XCTAssertEqual(String(reflecting: throwable), "ExplodingThrowable (failed to format description)")
    XCTAssertEqual("\(throwable)", "ExplodingThrowable (failed to format description)")
    #if canImport(Darwin)
    // Avoid swift-corelibs-foundation Error.localizedDescription bridging crash on Linux Swift 6.1.
    XCTAssertFalse(throwable.localizedDescription.isEmpty)
    #endif
    XCTAssertEqual(environment.interface.ExceptionCheck(environment), 0)
  }

  func testGetMessageThrows() throws {
    let environment = try jvm.environment()
    let throwable = try makeFixture(mode: "getMessage-throws", in: environment)

    XCTAssertEqual(throwable.description, "ExplodingThrowable (failed to format description)")
    XCTAssertEqual(environment.interface.ExceptionCheck(environment), 0)
  }

  func testToStringReturnsNull() throws {
    let environment = try jvm.environment()
    let throwable = try makeFixture(mode: "toString-returns-null", in: environment)

    XCTAssertEqual(throwable.description, "ExplodingThrowable (failed to format description)")
    XCTAssertEqual(environment.interface.ExceptionCheck(environment), 0)
  }

  func testToStringReturnsEmptyStringAndUnicode() throws {
    let environment = try jvm.environment()

    let empty = try makeFixture(mode: "toString-returns-empty", in: environment)
    XCTAssertEqual(empty.description, "")
    XCTAssertEqual(environment.interface.ExceptionCheck(environment), 0)

    let unicode = try makeFixture(mode: "toString-returns-unicode", in: environment)
    XCTAssertEqual(unicode.description, "boom 💥")
    XCTAssertEqual(environment.interface.ExceptionCheck(environment), 0)
  }

  func testPendingJNIExceptionIsPreserved() throws {
    let environment = try jvm.environment()
    let throwable = Throwable("hello", environment: environment)

    let runtimeClass = try XCTUnwrap(environment.interface.FindClass(environment, "java/lang/RuntimeException"))
    defer { environment.deleteLocalRef(runtimeClass) }
    XCTAssertEqual(environment.interface.ThrowNew(environment, runtimeClass, "pre-existing"), 0)
    XCTAssertNotEqual(environment.interface.ExceptionCheck(environment), 0)

    let pendingBefore = try XCTUnwrap(environment.interface.ExceptionOccurred(environment))
    defer { environment.deleteLocalRef(pendingBefore) }

    XCTAssertEqual(throwable.description, "java.lang.Throwable (pending JNI exception)")
    XCTAssertNotEqual(environment.interface.ExceptionCheck(environment), 0)

    let pendingAfter = try XCTUnwrap(environment.interface.ExceptionOccurred(environment))
    defer { environment.deleteLocalRef(pendingAfter) }
    environment.interface.ExceptionClear(environment)

    XCTAssertNotEqual(environment.interface.IsSameObject(environment, pendingBefore, pendingAfter), 0)
    XCTAssertEqual(environment.interface.ExceptionCheck(environment), 0)
  }

  func testCrossThreadDescription() async throws {
    let environment = try jvm.environment()
    let throwable = try makeFixture(mode: "toString-throws-self", in: environment)

    let description = await Task.detached {
      String(describing: throwable)
    }.value

    XCTAssertEqual(description, "ExplodingThrowable (failed to format description)")
  }
}
