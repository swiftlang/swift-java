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

public enum WorkerClient {
  public static func read(_ worker: some ChildWorker) -> Int64 {
    worker.read()
  }
}
