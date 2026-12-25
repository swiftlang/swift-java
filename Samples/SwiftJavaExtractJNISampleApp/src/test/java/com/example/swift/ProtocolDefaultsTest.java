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

package com.example.swift;

import org.junit.jupiter.api.Test;
import org.swift.swiftkit.core.SwiftArena;

import static org.junit.jupiter.api.Assertions.*;

public class ProtocolDefaultsTest {
    @Test
    void javaCallbacksInheritSwiftDefaults() throws Exception {
        DefaultOperations operations = () -> 10;
        assertEquals(12, operations.add(2));
        assertEquals(12, operations.total());
        assertEquals(12, MySwiftLibrary.callDefaultOperations(operations));
        assertThrows(GreeterError.class, () -> operations.add(-1));
    }

    @Test
    void defaultsPreserveJavaOverridesOfOtherDefaultedRequirements() throws Exception {
        DefaultOperations operations = new DefaultOperations() {
            public int seed() { return 10; }
            public int add(int value) { return 100 + value; }
        };
        assertEquals(102, operations.total());
        assertEquals(102, MySwiftLibrary.callDefaultOperations(operations));
    }

    @Test
    void swiftCanCallJavaOverride() throws Exception {
        DefaultOperations operations = new DefaultOperations() {
            public int seed() { return 10; }
            public int add(int value) { return 100 + value; }
            public int total() throws Exception { return DefaultOperations.super.total() + 1; }
        };
        assertEquals(103, MySwiftLibrary.callDefaultOperations(operations));
    }

    @Test
    void swiftBoxUsesTheConcreteWitness() throws Exception {
        try (var arena = SwiftArena.ofConfined()) {
            DefaultOperations operations = MySwiftLibrary.makeSwiftDefaultOperations(arena);
            assertEquals(12, operations.add(2));
            assertEquals(42, operations.total());
            assertEquals(42, MySwiftLibrary.callDefaultOperations(operations));
        }
    }
}
