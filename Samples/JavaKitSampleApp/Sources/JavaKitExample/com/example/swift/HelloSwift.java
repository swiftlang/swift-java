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

import java.util.function.Predicate;

// snippet.helloClass
public class HelloSwift {
    public double value;
    public static double initialValue = 3.14159;
    public String name = "Java";

    static {
        System.loadLibrary("JavaKitExample");
    }

    public HelloSwift() {
        this.value = initialValue;
    }

    native int sayHello(int x, int y);
    native String throwMessageFromSwift(String message) throws Exception;
    private static native int _addInSwift(int x, int y);

    public int add(int x, int y) {
        return _addInSwift(x, y);
    }

    // To be called back by the native code
    public double sayHelloBack(int i) {
        System.out.println("And hello back from " + name + "! You passed me " + i);
        return value;
    }

    public void greet(String name) {
        System.out.println("Salutations, " + name);
    }

    // method called 'init' to check we're able to handle these and not clash with swift 'init' keyword
    public long init(long value) {
        return value;
    }

    public String $echo(String value) {
        return value;
    }

    public Predicate<Integer> lessThanTen() {
        Predicate<Integer> predicate = i -> (i < 10);
        return predicate;
    }

    public String[] doublesToStrings(double[] doubles) {
        int size = doubles.length;
        String[] strings = new String[size];

        for(int i = 0; i < size; i++) {
            strings[i] = "" + doubles[i];
        }

        return strings;
    }

    public void throwMessage(String message) throws Exception {
        throw new Exception(message);
    }
}
// snippet.end
