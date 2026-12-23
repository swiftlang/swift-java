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

// Neither the wrapper type nor a parameter may shadow java.util.Objects.
public final class Objects {
  public func accept(_ java: [Int64], _ java_: [Int64], _ java$: [Int64]) {}
  public func take(_ java: Int64?, _ java__value: Int64) {}
  public func pair(_ java: (Int64, Int64), _ java__0: Int64) {}
  public func values<java: NamedItem>(_ item: java, _ ids: [Int64]) {}
  public func unnamed(_: (Int64, Int64, Int64) -> Int64) {}
}

public protocol NamedItem {
  func ping()
}
