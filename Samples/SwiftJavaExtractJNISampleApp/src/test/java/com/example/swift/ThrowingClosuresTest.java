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

package com.example.swift;

import org.junit.jupiter.api.Test;
import org.swift.swiftkit.core.SwiftArena;

import java.io.IOException;
import java.util.concurrent.atomic.AtomicBoolean;

import static org.junit.jupiter.api.Assertions.*;

public class ThrowingClosuresTest {
    @Test
    void voidClosureSucceeds() throws Exception {
        AtomicBoolean called = new AtomicBoolean(false);
        MySwiftLibrary.throwingClosureVoid(() -> called.set(true));
        assertTrue(called.get());
    }

    @Test
    void voidClosureRethrowsOriginalCheckedException() {
        // snippet.throwingClosureUsageJava
        IOException original = new IOException("Java closure failed");
        IOException thrown = assertThrows(IOException.class, () ->
            MySwiftLibrary.throwingClosureVoid(() -> {
                throw original;
            })
        );
        // snippet.end
        assertSame(original, thrown);
    }

    @Test
    void intClosureReturnsValue() throws Exception {
        long result = MySwiftLibrary.throwingClosureWithInt(21, (value) -> value * 2);
        assertEquals(42, result);
    }

    @Test
    void intClosureRethrowsOriginalRuntimeException() {
        IllegalStateException original = new IllegalStateException("bad state");
        IllegalStateException thrown = assertThrows(IllegalStateException.class, () ->
            MySwiftLibrary.throwingClosureWithInt(1, (value) -> {
                throw original;
            })
        );
        assertSame(original, thrown);
    }

    @Test
    void stringClosureReturnsValue() throws Exception {
        String result = MySwiftLibrary.throwingClosureWithString("swift", (value) -> value + "-java");
        assertEquals("swift-java", result);
    }

    @Test
    void stringClosureRethrowsOriginalException() {
        IOException original = new IOException("no string");
        IOException thrown = assertThrows(IOException.class, () ->
            MySwiftLibrary.throwingClosureWithString("swift", (value) -> {
                throw original;
            })
        );
        assertSame(original, thrown);
    }

    @Test
    void rethrowingClosure() throws Exception {
        assertEquals(7, MySwiftLibrary.rethrowingClosure(() -> 7L));

        IOException original = new IOException("rethrown");
        IOException thrown = assertThrows(IOException.class, () ->
            MySwiftLibrary.rethrowingClosure(() -> {
                throw original;
            })
        );
        assertSame(original, thrown);
    }

    @Test
    void exceptionHandledInSwiftDoesNotReachJava() {
        long result = MySwiftLibrary.throwingClosureHandledInSwift(() -> {
            throw new IOException("handled by Swift");
        });
        assertEquals(-1, result);

        // The JNI exception was cleared, so later calls work normally.
        assertEquals(5, MySwiftLibrary.throwingClosureHandledInSwift(() -> 5L));
    }

    @Test
    void escapingClosureRethrowsOriginalException() throws Exception {
        try (var arena = SwiftArena.ofConfined()) {
            ThrowingClosureStore store = ThrowingClosureStore.init(arena);

            store.setClosure(() -> 3L);
            assertEquals(3, store.call());

            IOException original = new IOException("escaping closure failed");
            store.setClosure(() -> {
                throw original;
            });
            IOException thrown = assertThrows(IOException.class, store::call);
            assertSame(original, thrown);

            assertEquals(-2, store.callHandlingError());
        }
    }
}
