package org.earthmetrictime

import kotlin.time.Instant

/** Adapter for the Kotlin standard library's [kotlin.time.Instant]. Goes through the instant, exactly. */
public fun Instant.toEmtInstant(): EmtInstant =
    EmtInstant.ofEpochSeconds(epochSeconds, nanosecondsOfSecond.toLong())

/**
 * Adapter for the Kotlin standard library's [kotlin.time.Instant]. Every EMT instant lies inside
 * its range; should that ever not hold, this throws [EmtRangeException] instead of clamping.
 */
public fun EmtInstant.toKotlinInstant(): Instant {
    val t = Instant.fromEpochSeconds(epochSeconds, nanoOfSecond)
    if (t.epochSeconds != epochSeconds || t.nanosecondsOfSecond != nanoOfSecond) {
        throw EmtRangeException("instant outside the range of kotlin.time.Instant")
    }
    return t
}
