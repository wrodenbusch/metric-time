package org.earthmetrictime;

import java.sql.Timestamp;

/**
 * Conversions for {@link java.sql.Timestamp}. Kept apart from {@link EmtInstant} so that the core
 * class does not need the {@code java.sql} module unless these are used.
 */
public final class EmtSql {

    private EmtSql() {
    }

    /** The instant of a timestamp, with its nanoseconds. Exact. */
    public static EmtInstant toEmt(Timestamp timestamp) {
        return EmtInstant.of(timestamp.toInstant());
    }

    /**
     * A timestamp for the same instant, with nanoseconds. Exact.
     *
     * @throws IllegalArgumentException if beyond the range of a {@code long} of milliseconds
     */
    public static Timestamp toTimestamp(EmtInstant emt) {
        return Timestamp.from(emt.toInstant());
    }
}
