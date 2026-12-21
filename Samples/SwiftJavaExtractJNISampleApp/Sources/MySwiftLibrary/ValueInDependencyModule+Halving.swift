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

import MySwiftDependencyLibrary

// A second file extending the same type: its thunks go in this file's output.
extension ValueInDependencyModule {
  public init(halving other: Int32) {
    self.init(value: other / 2)
  }

  public func halved() -> Int32 {
    value / 2
  }
}
