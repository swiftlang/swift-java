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

import SwiftJava

// snippet.primitiveArrays
public func byteArray(array: [UInt8]) -> [UInt8] {
  array
}

public func intArray(array: [Int32]) -> [Int32] {
  array
}

public func doubleArray(array: [Double]) -> [Double] {
  array
}

public func stringArray(array: [String]) -> [String] {
  array
}
// snippet.end

public func booleanArray(array: [Bool]) -> [Bool] {
  array
}

public func byteArrayExplicit(array: [UInt8]) -> [UInt8] {
  array
}

public func charArray(array: [UInt16]) -> [UInt16] {
  array
}

public func shortArray(array: [Int16]) -> [Int16] {
  array
}

public func longArray(array: [Int64]) -> [Int64] {
  array
}

public func floatArray(array: [Float]) -> [Float] {
  array
}

// snippet.customTypeArrays
public func objectArray(array: [MySwiftClass]) -> [MySwiftClass] {
  array
}

public func nestedByteArray(array: [[UInt8]]) -> [[UInt8]] {
  array
}

public func nestedStringArray(array: [[String]]) -> [[String]] {
  array
}
// snippet.end

public func nestedLongArray(array: [[Int64]]) -> [[Int64]] {
  array
}

public func maybeLongArray(present: Bool) -> [Int64]? {
  present ? [1, 2] : nil
}

public func nestedObjectArray(array: [[MySwiftClass]]) -> [[MySwiftClass]] {
  array
}

public func nestedObjectArray3(array: [[[MySwiftClass]]]) -> [[[MySwiftClass]]] {
  array
}
