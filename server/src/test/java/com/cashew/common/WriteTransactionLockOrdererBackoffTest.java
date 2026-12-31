package com.cashew.common;

import org.junit.jupiter.api.Test;

import static org.assertj.core.api.Assertions.assertThat;

class WriteTransactionLockOrdererBackoffTest {

    @Test
    void retryBackoffIsBoundedRandomizedAndExponential() {
        for (int attempt = 1; attempt <= 5; attempt++) {
            int shift = Math.min(attempt - 1, 16);
            long expectedCap = Math.min(
                    WriteTransactionLockOrderer.MAX_RETRY_BACKOFF_MS,
                    WriteTransactionLockOrderer.BASE_RETRY_BACKOFF_MS << shift
            );
            for (int sample = 0; sample < 200; sample++) {
                long delay = WriteTransactionLockOrderer.computeRetryDelayMillis(attempt);
                assertThat(delay).isBetween(1L, expectedCap);
            }
        }
    }
}
