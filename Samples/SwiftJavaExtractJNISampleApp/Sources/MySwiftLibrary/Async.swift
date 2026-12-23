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

import SwiftJava

// snippet.asyncDefinition
public func asyncSum(i1: Int64, i2: Int64) async -> Int64 {
  i1 + i2
}

public func asyncSleep() async throws {
  try await Task.sleep(for: .milliseconds(500))
}
// snippet.end

public func asyncCopy(myClass: MySwiftClass) async throws -> MySwiftClass {
  let new = MySwiftClass(x: myClass.x, y: myClass.y)
  try await Task.sleep(for: .milliseconds(500))
  return new
}

/// Issue #968. Java closes the arguments' arena before allowing Swift to read them.
public final class AsyncArgumentProbe: Sendable {
  private let gate = AsyncStream<Void>.makeStream()

  public init() {}

  public func allowRead() {
    gate.continuation.finish()
  }

  public func sum(_ value: MySwiftClass, _ other: some ProtocolA) async -> Int64 {
    var iterator = gate.stream.makeAsyncIterator()
    _ = await iterator.next()
    return value.x + other.constantA
  }
}

public func asyncPick(_ x: Int64, _ x$value: Int64) async -> Int64 {
  x$value
}

public func asyncStoreCallback(_ pair: (() -> Void, MySwiftClass), in manager: CallbackManager) async -> Int64 {
  manager.setCallback(callback: pair.0)
  return pair.1.x
}

public func asyncOptional(i: Int64) async throws -> Int64? {
  try await Task.sleep(for: .milliseconds(100))
  return i
}

public func asyncThrows() async throws {
  throw MySwiftError.swiftError
}

/// Issue #915. `Future.get()` reports failure as `ExecutionException`.
/// The generated async thunk must complete the outer future with that
/// exception's cause, not with the wrapper itself.
public func asyncThrowsJavaFailure() async throws {
  let cause = RuntimeException("Java async failed")
  throw ExecutionException(cause)
}

public func asyncString(input: String) async -> String {
  input
}

/// Suspends, so the Java future is completed from a thread of Swift's
/// cooperative pool rather than from the calling Java thread.
public func asyncStringAfterSuspending(input: String) async throws -> String {
  try await Task.sleep(for: .milliseconds(1))
  return input
}
