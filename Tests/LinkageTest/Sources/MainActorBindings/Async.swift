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

// Compile JNI thunks whose task must inherit the module's default isolation.
public nonisolated final class Payload {}

public func visit(_ callback: () -> Void) async {
  callback()
}

public func load() async -> Payload {
  Payload()
}
