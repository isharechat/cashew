package com.cashew.common;

public final class Uint64Strings {

    private Uint64Strings() {
    }

    public static String format(long value) {
        if (value < 0) {
            throw new IllegalArgumentException("Uint64String value must be non-negative, got: " + value);
        }
        return Long.toString(value);
    }
}
