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

/** A generic class with static nested classes. */
public class Box<T> {
    public static class Options {
        public static Options standard() {
            return new Options();
        }

        public String describe() {
            return "standard";
        }
    }

    public static class Builder<T> {
        public Options options = new Options();

        public Builder<T> withOptions(Options options) {
            this.options = options;
            return this;
        }
    }

    protected final Options options;

    protected Box(Options options) {
        this.options = options;
    }

    public Options getOptions() {
        return options;
    }
}
