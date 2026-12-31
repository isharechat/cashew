package com.cashew.meta;

import java.util.UUID;

public record AppMeta(
        UUID instanceId,
        long syncEpoch,
        long authEpoch
) {
}
