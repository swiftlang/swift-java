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

import SwiftJavaJNICore

// Translate all Java Throwable instances in a Swift error.
extension Throwable: Error, CustomStringConvertible {
  /// Returns a description of this `Throwable` without trapping or recursing
  /// if formatting fails on the JVM side.
  public var description: String {
    let fallbackClassName = type(of: self).fullJavaClassName
    guard let this = javaThisOptional,
      let environment = try? JavaVirtualMachine.shared().environment()
    else {
      return fallbackClassName
    }
    // JNI forbids calling most functions (including GetObjectClass and
    // CallObjectMethodA) while an exception is pending. Leave the caller's
    // pending exception untouched and avoid executing Java code.
    if environment.interface.ExceptionCheck(environment) != 0 {
      return "\(fallbackClassName) (pending JNI exception)"
    }

    guard environment.interface.PushLocalFrame(environment, 8) == JNI_OK else {
      environment.interface.ExceptionClear(environment)
      return fallbackClassName
    }
    defer { _ = environment.interface.PopLocalFrame(environment, nil) }

    guard let thisClass = environment.interface.GetObjectClass(environment, this) else {
      environment.interface.ExceptionClear(environment)
      return fallbackClassName
    }

    if let description = Self.safeCallNoArgStringMethod(
      name: "toString",
      on: this,
      class: thisClass,
      in: environment
    ) {
      return description
    }

    let className = Self.safeClassName(of: thisClass, in: environment) ?? fallbackClassName
    return "\(className) (failed to format description)"
  }

  /// Invoke a `() -> String` instance method via raw JNI, clearing any
  /// exception it raises and returning `nil` if lookup, invocation, result,
  /// or string conversion fails.
  private static func safeCallNoArgStringMethod(
    name: String,
    on target: jobject,
    class targetClass: jclass,
    in environment: JNIEnvironment
  ) -> String? {
    guard
      let methodID = environment.interface.GetMethodID(
        environment,
        targetClass,
        name,
        "()Ljava/lang/String;"
      )
    else {
      environment.interface.ExceptionClear(environment)
      return nil
    }

    let rawResult = environment.interface.CallObjectMethodA(environment, target, methodID, nil)
    if environment.interface.ExceptionCheck(environment) != 0 {
      environment.interface.ExceptionClear(environment)
      return nil
    }
    guard let javaString = rawResult else {
      return nil
    }

    return safeExtractString(javaString, in: environment)
  }

  /// Retrieve the runtime Java class name via `Class.getName()`.
  private static func safeClassName(
    of objectClass: jclass,
    in environment: JNIEnvironment
  ) -> String? {
    guard let classOfClass = environment.interface.GetObjectClass(environment, objectClass) else {
      environment.interface.ExceptionClear(environment)
      return nil
    }
    return safeCallNoArgStringMethod(
      name: "getName",
      on: objectClass,
      class: classOfClass,
      in: environment
    )
  }

  /// Convert a non-null `jstring` to a Swift `String` without force-unwrapping
  /// or trapping on JNI errors, including modified UTF-8 (NUL and non-BMP).
  private static func safeExtractString(
    _ javaString: jstring,
    in environment: JNIEnvironment
  ) -> String? {
    guard let cString = environment.interface.GetStringUTFChars(environment, javaString, nil) else {
      environment.interface.ExceptionClear(environment)
      return nil
    }
    defer { environment.interface.ReleaseStringUTFChars(environment, javaString, cString) }

    if let string = String(validatingCString: cString) {
      return string
    }

    let length = environment.interface.GetStringLength(environment, javaString)
    guard length >= 0 else {
      environment.interface.ExceptionClear(environment)
      return nil
    }
    return withUnsafeTemporaryAllocation(of: UInt16.self, capacity: Int(length)) { buffer in
      environment.interface.GetStringRegion(environment, javaString, 0, length, buffer.baseAddress)
      if environment.interface.ExceptionCheck(environment) != 0 {
        environment.interface.ExceptionClear(environment)
        return nil
      }
      return String(decoding: buffer, as: UTF16.self)
    }
  }
}

extension JavaClass<Throwable> {
  /// Determine whether this instance is a checked exception (which must be
  /// handled) vs. an unchecked exception (which is not handled).
  public var isCheckedException: Bool {
    !self.is(RuntimeException.self) && !self.is(JavaError.self)
  }
}
