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

// snippet.throwingClosureDefinition
public func throwingClosureVoid(closure: () throws -> Void) throws {
  try closure()
}

public func throwingClosureWithInt(input: Int64, closure: (Int64) throws -> Int64) throws -> Int64 {
  try closure(input)
}
// snippet.end

public func throwingClosureWithString(input: String, closure: (String) throws -> String) throws -> String {
  try closure(input)
}

public func rethrowingClosure(closure: () throws -> Int64) rethrows -> Int64 {
  try closure()
}

/// Swift handles the Java exception itself, so nothing reaches the Java caller.
public func throwingClosureHandledInSwift(closure: () throws -> Int64) -> Int64 {
  (try? closure()) ?? -1
}

public class ThrowingClosureStore {
  private var closure: (() throws -> Int64)?

  public init() {}

  public func setClosure(closure: @escaping () throws -> Int64) {
    self.closure = closure
  }

  public func call() throws -> Int64 {
    guard let closure else {
      return -1
    }
    return try closure()
  }

  /// Swift handles the Java exception itself, so nothing reaches the Java caller.
  public func callHandlingError() -> Int64 {
    guard let closure else {
      return -1
    }
    return (try? closure()) ?? -2
  }
}
