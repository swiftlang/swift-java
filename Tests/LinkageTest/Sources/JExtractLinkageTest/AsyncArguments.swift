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
}

// The module name can also be the name of a user type.
enum Swift {}

// A receiver or callback parameter may shadow a name used by the thunk.
public final class CallbackOwner {
  public func enumerate(_ task$body: Int64, _ SwiftJava: () -> Void) async { SwiftJava() }
  public func call(_ selfPointer: Int64?) async {}
  public func visit(_ withExtendedLifetime: () -> Void, _ withExtendedLifetime$jni: Int64, _ Swift: () -> Void) async {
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
