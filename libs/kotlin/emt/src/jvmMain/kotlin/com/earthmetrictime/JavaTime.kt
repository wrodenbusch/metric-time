@file:JvmName("EmtJavaTime")

package com.earthmetrictime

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
        Math.addExact(epochSeconds, duration.seconds),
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
    EmtDuration.format(toNanos(), unit, precision)
