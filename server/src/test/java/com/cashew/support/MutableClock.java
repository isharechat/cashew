package com.cashew.support;

import com.cashew.common.TimeFormatters;

import java.time.Clock;
import java.time.Duration;
import java.time.Instant;
import java.time.ZoneId;
import java.util.concurrent.atomic.AtomicReference;

public class MutableClock extends Clock {

    private final ZoneId zone;
    private final AtomicReference<Instant> fixedInstant = new AtomicReference<>();

    public MutableClock() {
        this(TimeFormatters.BIZ_ZONE);
    }

    private MutableClock(ZoneId zone) {
        this.zone = zone;
    }

    public void freezeAt(Instant instant) {
        fixedInstant.set(instant);
    }

    public void advanceBy(Duration duration) {
        Instant current = instant();
        fixedInstant.set(current.plus(duration));
    }

    public void reset() {
        fixedInstant.set(null);
    }

    @Override
    public ZoneId getZone() {
        return zone;
    }

    @Override
    public Clock withZone(ZoneId zone) {
        MutableClock copy = new MutableClock(zone);
        copy.fixedInstant.set(this.fixedInstant.get());
        return copy;
    }

    @Override
    public Instant instant() {
        Instant fixed = fixedInstant.get();
        return fixed != null ? fixed : Instant.now();
    }
}
