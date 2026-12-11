@file:JvmName("EmtJavaTime")

package org.earthmetrictime

import java.time.Clock
import java.time.Instant
import java.time.OffsetDateTime
import java.time.ZoneId
import java.time.ZonedDateTime

// Adapters for java.time. Every conversion goes through the instant; no year number is ever copied.

/** The EMT reading of a [java.time.Instant]. */
public fun Instant.toEmtInstant(): EmtInstant = EmtInstant.ofEpochSeconds(epochSecond, nano.toLong())

/** The [java.time.Instant] of an EMT instant. Throws [java.time.DateTimeException] beyond java.time's range. */
public fun EmtInstant.toJavaInstant(): Instant = Instant.ofEpochSecond(epochSeconds, nanoOfSecond.toLong())

/** The EMT reading of a zoned date-time. The zone only locates the instant; EMT itself has none. */
public fun ZonedDateTime.toEmtInstant(): EmtInstant = toInstant().toEmtInstant()

/** The EMT reading of an offset date-time. */
public fun OffsetDateTime.toEmtInstant(): EmtInstant = toInstant().toEmtInstant()

/** What a wall clock in [zone] shows at this EMT instant. */
public fun EmtInstant.atZone(zone: ZoneId): ZonedDateTime = toJavaInstant().atZone(zone)

/** The current EMT instant according to a [java.time.Clock] (useful in tests). */
public fun Clock.emtInstant(): EmtInstant = instant().toEmtInstant()

/** Adds a [java.time.Duration]. */
public operator fun EmtInstant.plus(duration: java.time.Duration): EmtInstant =
    EmtInstant.ofEpochSeconds(
        Exact.addExact(epochSeconds, duration.seconds),
        nanoOfSecond.toLong() + duration.nano,
    )

/** The exact [java.time.Duration] from this instant to [other]. */
public fun EmtInstant.durationUntil(other: EmtInstant): java.time.Duration =
    java.time.Duration.ofSeconds(
        other.epochSeconds - epochSeconds,
        (other.nanoOfSecond - nanoOfSecond).toLong(),
    )

/** `0.062d`, `62.500md`, … for a [java.time.Duration]. */
public fun java.time.Duration.toEmtString(unit: EmtUnit = EmtUnit.DAY, precision: Int = 3): String =
    toEmtSpan().format(unit, precision)

/** The exact [EmtSpan] of a [java.time.Duration] — every java.time duration fits, with no 64-bit limit. */
public fun java.time.Duration.toEmtSpan(): EmtSpan {
    // seconds may be Long.MIN_VALUE; split before negating so nothing overflows.
    val negative = isNegative
    var sec = seconds
    var nano = nano.toLong()
    if (negative && nano > 0) { sec += 1; nano = 1_000_000_000L - nano }
    // now |value| = |sec| seconds + nano nanoseconds, with sec <= 0 when negative
    val days = if (negative) -(sec / 86_400L) else sec / 86_400L
    val secOfDay = if (negative) -(sec % 86_400L) else sec % 86_400L
    return EmtSpan.of(negative, days, secOfDay * 1_000_000_000L + nano)
}
