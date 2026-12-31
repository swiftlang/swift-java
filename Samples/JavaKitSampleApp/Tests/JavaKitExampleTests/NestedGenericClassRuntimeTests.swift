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

import JavaKitExample
import SwiftJava
import Testing

@Suite
struct NestedGenericClassRuntimeTests {

  let jvm = try JavaKitSampleJVM.shared

  @Test
  func staticMethodOfNestedClass() throws {
    let optionsClass = try JavaClass<Box<JavaObject>.Options>(environment: jvm.environment())
    #expect(optionsClass.standard().describe() == "standard")
  }

  @Test
  func nestedClassExtendsNestedClassOfGenericSuperclass() throws {
    let env = try jvm.environment()

    let builder = LockedBox<JavaObject>.Builder<JavaString>(environment: env)
    _ = builder.withOptions(LockedBox<JavaObject>.LockedOptions(environment: env))
    let box: LockedBox<JavaString> = builder.build()
    #expect(box.getOptions().describe() == "locked")
  }
}
