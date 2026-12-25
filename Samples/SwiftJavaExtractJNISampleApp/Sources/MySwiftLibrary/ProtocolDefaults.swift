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

public protocol DefaultOperations {
  func seed() -> Int32
  func add(_ value: Int32) throws -> Int32
  func total() throws -> Int32
}

extension DefaultOperations {
  public func add(_ value: Int32) throws -> Int32 {
    guard value >= 0 else { throw GreeterError() }
    return seed() + value
  }

  public func total() throws -> Int32 {
    try add(2)
  }
}

public func callDefaultOperations(_ operations: some DefaultOperations) throws -> Int32 {
  try operations.total()
}

private struct SwiftOverride: DefaultOperations {
  func seed() -> Int32 { 10 }
  func total() -> Int32 { 42 }
}

public func makeSwiftDefaultOperations() -> any DefaultOperations {
  SwiftOverride()
}
