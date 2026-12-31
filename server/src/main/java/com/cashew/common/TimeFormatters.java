package com.cashew.common;

import java.time.Instant;
import java.time.OffsetDateTime;
import java.time.ZoneId;
import java.time.temporal.ChronoUnit;

public final class TimeFormatters {

    public static final String BIZ_TIMEZONE_ID = "Asia/Shanghai";
    public static final ZoneId BIZ_ZONE = ZoneId.of(BIZ_TIMEZONE_ID);
    public static final String CURRENCY_CODE = "CNY";

    private TimeFormatters() {
    }

    public static OffsetDateTime toBizOffsetDateTime(Instant instant) {
        if (instant == null) {
            return null;
        }
        return instant.truncatedTo(ChronoUnit.MICROS).atZone(BIZ_ZONE).toOffsetDateTime();
    }
}
