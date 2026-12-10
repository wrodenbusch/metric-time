package com.earthmetrictime

import kotlin.time.Instant

/** Adapter for the Kotlin standard library's [kotlin.time.Instant]. Goes through the instant, exactly. */
public fun Instant.toEmtInstant(): EmtInstant =
    EmtInstant.ofEpochSeconds(epochSeconds, nanosecondsOfSecond.toLong())

/** Adapter for the Kotlin standard library's [kotlin.time.Instant]. */
public fun EmtInstant.toKotlinInstant(): Instant =
    Instant.fromEpochSeconds(epochSeconds, nanoOfSecond)
