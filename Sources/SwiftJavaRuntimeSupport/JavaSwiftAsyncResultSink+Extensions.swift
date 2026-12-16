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

import SwiftJava

public typealias SwiftAsyncResultSink = JavaSwiftAsyncResultSink<JavaObject, JavaObject>

extension SwiftAsyncResultSink {
  public func bind(_ task: Task<Void, Never>) {
    let pointer = UnsafeMutablePointer<Task<Void, Never>>.allocate(capacity: 1)
    pointer.initialize(to: task)
    bindTask(Int64(Int(bitPattern: pointer)))
  }

  public func fail(_ error: any Error, in environment: JNIEnvironment) {
    environment.withUnwrappedAsyncThrowable(for: error) { throwable in
      fail(throwable)
    }
  }
}

@JavaImplementation("org.swift.swiftkit.core.SwiftAsyncResultSink")
extension SwiftAsyncResultSink {
  @JavaMethod
  public static func finishTask(
    environment: UnsafeMutablePointer<JNIEnv?>!,
    taskPointer: Int64
  ) {
    let pointer = UnsafeMutablePointer<Task<Void, Never>>(bitPattern: Int(taskPointer))!
    let task = pointer.move()
    pointer.deallocate()
    task.cancel()
  }
}
