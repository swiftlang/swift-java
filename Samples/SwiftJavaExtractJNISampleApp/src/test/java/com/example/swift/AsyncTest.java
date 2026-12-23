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

import com.example.swift.MySwiftClass;
import com.example.swift.MySwiftLibrary;
import org.junit.jupiter.api.Test;
import org.swift.swiftkit.core.SwiftArena;
import org.swift.swiftkit.core.tuple.Tuple2;

import java.lang.ref.WeakReference;
import java.time.Duration;
import java.util.ArrayList;
import java.util.List;
import java.util.Optional;
import java.util.OptionalDouble;
import java.util.OptionalInt;
import java.util.OptionalLong;
import java.util.concurrent.CompletableFuture;
import java.util.concurrent.ExecutionException;
import java.util.concurrent.Future;
import java.util.concurrent.TimeUnit;
import java.util.concurrent.atomic.AtomicBoolean;

import static org.junit.jupiter.api.Assertions.*;

public class AsyncTest {
    @Test
    void asyncSum() throws Exception {
        // snippet.asyncUsageJava
        Future<Long> future = MySwiftLibrary.asyncSum(10, 12);

        Long result = future.get();
        assertEquals(22, result);
        // snippet.end
    }

    @Test
    void asyncSleep() throws Exception {
        // snippet.asyncSleepUsageJava
        Future<Void> future = MySwiftLibrary.asyncSleep();
        future.get();
        // snippet.end
    }

    @Test
    void asyncCopy() throws Exception {
        // snippet.asyncCopyUsageJava
        try (var arena = SwiftArena.ofConfined()) {
            MySwiftClass obj = MySwiftClass.init(10, 5, arena);
            Future<MySwiftClass> future = MySwiftLibrary.asyncCopy(obj, arena);

            MySwiftClass result = future.get();

            assertEquals(10, result.getX());
            assertEquals(5, result.getY());
        }
        // snippet.end
    }

    @Test
    void asyncArgumentsOutliveTheirArena() throws Exception {
        try (var arena = SwiftArena.ofConfined()) {
            var probe = AsyncArgumentProbe.init(arena);
            Future<Long> result;
            try (var inputs = SwiftArena.ofConfined()) {
                var value = MySwiftClass.init(10, 5, inputs);
                var other = ConcreteProtocolAB.init(32, 1, inputs);
                result = probe.sum(value, other);
            }
            probe.allowRead();
            assertEquals(42L, result.get(5, TimeUnit.SECONDS));
        }
    }

    @Test
    void asyncArgumentDoesNotShadowLaterParameter() throws Exception {
        assertEquals(42L, MySwiftLibrary.asyncPick(11, 42).get(5, TimeUnit.SECONDS));
    }

    @Test
    void asyncTupleCallbackSurvivesCompletion() throws Exception {
        try (var arena = SwiftArena.ofConfined()) {
            var manager = CallbackManager.init(arena);
            var called = new AtomicBoolean();
            Runnable callback = () -> called.set(true);
            var callbackRef = new WeakReference<>(callback);
            Future<Long> result;
            try (var inputs = SwiftArena.ofConfined()) {
                var value = MySwiftClass.init(42, 0, inputs);
                assertThrows(NullPointerException.class,
                        () -> MySwiftLibrary.asyncStoreCallback(new Tuple2<>(null, value), manager));
                result = MySwiftLibrary.asyncStoreCallback(new Tuple2<>(callback, value), manager);
            }
            callback = null;
            assertEquals(42L, result.get(5, TimeUnit.SECONDS));

            // Swift's stored closure must keep the Java callback alive after completion.
            System.gc();
            assertNotNull(callbackRef.get());
            assertFalse(called.get());
            manager.triggerCallback();
            assertTrue(called.get());
        }
    }

    @Test
    void asyncThrows() {
        Future<Void> future = MySwiftLibrary.asyncThrows();

        ExecutionException ex = assertThrows(ExecutionException.class, future::get);

        Throwable cause = ex.getCause();
        assertNotNull(cause);
        assertEquals(MySwiftError.class, cause.getClass());
        assertEquals("swiftError", cause.getMessage());
    }

    @Test
    void asyncThrowsJavaFailure_preservesRuntimeExceptionCause() {
        Future<Void> future = MySwiftLibrary.asyncThrowsJavaFailure();

        ExecutionException ex = assertThrows(ExecutionException.class, future::get);
        Throwable cause = ex.getCause();
        assertNotNull(cause);
        assertEquals(RuntimeException.class, cause.getClass());
        assertEquals("Java async failed", cause.getMessage());
    }

    @Test
    void asyncOptional() throws Exception {
        Future<OptionalLong> future = MySwiftLibrary.asyncOptional(42);
        assertEquals(OptionalLong.of(42), future.get());
    }

    @Test
    void asyncString() throws Exception {
        Future<String> future = MySwiftLibrary.asyncString("hey");
        assertEquals("hey", future.get());
    }

    /// The future is completed from a thread of Swift's cooperative pool, which never returns to Java.
    /// Local refs made there must not keep the result alive until that thread detaches.
    @Test
    void asyncString_resultIsCollectable() throws Exception {
        int count = 100;
        List<WeakReference<String>> results = new ArrayList<>();
        for (int i = 0; i < count; i++) {
            results.add(new WeakReference<>(MySwiftLibrary.asyncStringAfterSuspending("result " + i).get()));
        }

        long alive = count;
        for (int attempt = 0; attempt < 10 && alive > 0; attempt++) {
            System.gc();
            Thread.sleep(50);
            alive = results.stream().filter(ref -> ref.get() != null).count();
        }

        // The last results may still be referenced by a frame that is being popped.
        assertTrue(alive <= 5, alive + " of " + count + " results are still reachable");
    }
}
