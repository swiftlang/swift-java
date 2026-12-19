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

import JExtractSwiftLib
import SwiftJavaConfigurationShared
import Testing

/// A protocol used as a type without `any` (allowed in Swift 5 mode) is an existential, like `any P`.
@Suite
struct JNIImplicitExistentialTests {
  let source =
    """
    public protocol Client {
      func ping() -> Int
    }

    public struct Clients {
      public let client: Client
    }
    """

  @Test
  func boxIsPublicForOtherModules_javaBindings() throws {
    try assertOutput(
      input: source,
      .jni,
      .java,
      expectedChunks: [
        "public final class ClientBox implements JNISwiftInstance, Client {",
        "return ClientBox.wrapMemoryAddressUnsafe(result.selfPointer, result.selfTypePointer, swiftArena);",
      ]
    )
  }
}
