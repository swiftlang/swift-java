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

/** Nested classes that extend the nested classes of a generic superclass. */
public class LockedBox<T> extends Box<T> {
    public static class LockedOptions extends Box.Options {
        @Override
        public String describe() {
            return "locked";
        }
    }

    public static class Builder<T> extends Box.Builder<T> {
        public LockedBox<T> build() {
            return new LockedBox<>(options);
        }
    }

    protected LockedBox(Options options) {
        super(options);
    }
}
