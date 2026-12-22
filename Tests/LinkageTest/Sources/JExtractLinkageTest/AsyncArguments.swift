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

import Distributed

// Compile the generated JNI thunks in Swift 6. The element type deliberately lacks Sendable.
public final class Item {
  @MainActor public static func load(_ items: [Item]) async {}

  public static func read(_ worker: some ChildWorker) -> Int64 {
    worker.read()
  }
}

// The module name can also be the name of a user type.
enum Swift {}

// Neither the Java null check nor the Swift receiver may shadow a user declaration.
public final class Objects {
  public func enumerate(_ callback: () -> Void) async { callback() }
  public func call(_ selfPointer: Int64?) async {}
  public func accept(_ java: [Int64], _ java_: [Int64], _ java$: [Int64]) {}
  public func take(_ java: Int64?, _ java__value: Int64) {}
  public func pair(_ java: (Int64, Int64), _ java__0: Int64) {}
  public func visit(_ withExtendedLifetime: () -> Void, _ Swift: () -> Void) async {
    withExtendedLifetime()
    Swift()
  }
}

public actor Store {
  public func add(_ items: [Item]) {}
  public func index(_ items: [String: Item]) {}
  public func consume(_ pair: ([Item], Int64)) {}
  public func add(_ items: [Int64], on target: isolated Store) {}
  @MainActor public func put(_ values: [Int64]) {}
  public func parenthesized(_ values: ([Int64])) {}

  public func count(_ items: [Item], offset: Int64) async throws -> Int64 {
    Int64(items.count) + offset
  }
}

public distributed actor Remote {
  public typealias ActorSystem = LocalTestingDistributedActorSystem

  public distributed func sum(_ values: [Int64]) -> Int64 {
    values.reduce(0, +)
  }
}

public struct Counter {
  private var count = 0

  public var next: Int {
    mutating get async {
      count += 1
      return count
    }
  }

  public subscript(_ step: Int) -> Int {
    mutating get async {
      count += step
      return count
    }
  }
}

// Skipping a mutating requirement must still leave a complete box for read().
public protocol Worker {
  mutating func reset() async
  func read() -> Int64
}

public protocol ChildWorker: Worker {}

public protocol BufferConsumer {
  func consume(_: UnsafeRawBufferPointer) async
  func read() -> Int64
}
