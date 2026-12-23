//===----------------------------------------------------------------------===//
//
// This source file is part of the Swift.org open source project
//
// Copyright (c) 2024-2026 Apple Inc. and the Swift.org project authors
// Licensed under Apache License v2.0
//
// See LICENSE.txt for license information
// See CONTRIBUTORS.txt for the list of Swift.org project authors
//
// SPDX-License-Identifier: Apache-2.0
//
//===----------------------------------------------------------------------===//

public final class JExtractLinkageTest {
  public init() {}

  public func hello() -> String {
    "Hello from JExtractLinkageTest"
  }

  // Only the public overload is exported, but the generated thunk sees both.
  public func copy() throws -> JExtractLinkageTest {
    JExtractLinkageTest()
  }

  internal func copy() throws -> String {
    hello()
  }
}
