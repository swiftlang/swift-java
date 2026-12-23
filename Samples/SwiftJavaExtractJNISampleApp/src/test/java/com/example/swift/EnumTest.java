//===----------------------------------------------------------------------===//
//
// This source file is part of the Swift.org open source project
//
// Copyright (c) 2024 Apple Inc. and the Swift.org project authors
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

import java.util.List;
import java.util.Optional;

public class EnumTest {
    @Test
    void enumWithValueCases() {
        try (var arena = SwiftArena.ofConfined()) {
            EnumWithValueCases e = EnumWithValueCases.firstCase(48, arena);
            EnumWithValueCases.FirstCaseCase c = (EnumWithValueCases.FirstCaseCase) e.getCase();
            assertNotNull(c);
        }
    }

    @Test
    void enumWithClosurePayload() {
        try (var arena = SwiftArena.ofConfined()) {
            var even = EnumWithClosurePayload.custom(value -> value % 2 == 0, arena);
            assertTrue(even.matches(4));
            assertFalse(even.matches(3));
            assertInstanceOf(EnumWithClosurePayload.CustomCase.class, even.getCase());
            assertTrue(EnumWithClosurePayload.all(arena).matches(3));
        }
    }

    @Test
    void enumWithBacktick() {
        try (var arena = SwiftArena.ofConfined()) {
            EnumWithBacktick e = EnumWithBacktick.default_(arena);
            assertTrue(e.getAsDefault().isPresent());
        }
    }

    @Test
    void enumWithCaseNameValue() {
        try (var arena = SwiftArena.ofConfined()) {
            var success = EnumWithCaseNameValue.Success.init("ok", arena);
            EnumWithCaseNameValue e = EnumWithCaseNameValue.success(success, arena);

            switch (e.getCase(arena)) {
            case EnumWithCaseNameValue.SuccessCase(var s):
                assertEquals("ok", s.getMessage());
            }
        }
    }

    @Test
    void enumCaseNamedAfterEnclosingType() {
        try (var arena = SwiftArena.ofConfined()) {
            var component = Calendar.Component.calendar(arena);
            assertTrue(component.getAsCalendar().isPresent());
            assertInstanceOf(Calendar.Component.CalendarCase.class, component.getCase());
        }
    }

    @Test
    void complexAssociatedValues_generic() {
        try (var arena = SwiftArena.ofConfined()) {
            var e = ComplexAssociatedValues.generic(
                    MyIDs.makeIntID(42L, arena),
                    MySwiftLibrary.makeIntGenericEnum(arena),
                    arena
            );
            assertEquals(
                    Optional.of("42"),
                    e.getAsGeneric(arena).map(v -> v.arg0().getDescription())
            );
        }
    }

    @Test
    void complexAssociatedValues_optionalTypealiasedGeneric() {
        try (var arena = SwiftArena.ofConfined()) {
            var e = ComplexAssociatedValues.optionalTypealiasedGeneric(
                    Optional.of(MyIDs.makeIntID(42L, arena)),
                    arena
            );
            assertDoesNotThrow(() -> {
                var id = e.getAsOptionalTypealiasedGeneric(arena).orElseThrow().id();
                assertEquals(Optional.of("42"), id.map(MyID::getDescription));
            });
        }
    }

    @Test
    void complexAssociatedValues_array() {
        try (var arena = SwiftArena.ofConfined()) {
            var e = ComplexAssociatedValues.array(
                    new String[]{"Hello", "World"},
                    arena
            );
            assertDoesNotThrow(() -> {
                var value = e.getAsArray().orElseThrow().arg0();
                assertArrayEquals(new String[]{"Hello", "World"}, value);
            });
        }
    }
}
