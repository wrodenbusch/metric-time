package org.earthmetrictime.datetime

import org.earthmetrictime.EmtInstant
import org.earthmetrictime.toEmtInstant
import org.earthmetrictime.toKotlinInstant
import kotlinx.datetime.LocalDate
import kotlinx.datetime.LocalDateTime
import kotlinx.datetime.TimeZone
import kotlinx.datetime.atStartOfDayIn
import kotlinx.datetime.toInstant
import kotlinx.datetime.toLocalDateTime

// Adapters for kotlinx-datetime (0.7 and later, where the instant type is kotlin.time.Instant;
// that adapter lives in the core module). Every conversion goes through the instant.

/** What a wall clock in [timeZone] shows at this EMT instant. */
public fun EmtInstant.toLocalDateTime(timeZone: TimeZone): LocalDateTime =
    toKotlinInstant().toLocalDateTime(timeZone)

/** The EMT reading of a wall-clock date-time in [timeZone]. The zone only locates the instant. */
public fun LocalDateTime.toEmtInstant(timeZone: TimeZone): EmtInstant =
    toInstant(timeZone).toEmtInstant()

/** The EMT instant at which a Gregorian calendar date begins in [timeZone]. */
public fun LocalDate.atStartOfDayInEmt(timeZone: TimeZone): EmtInstant =
    atStartOfDayIn(timeZone).toEmtInstant()

/** The Gregorian calendar date in UTC of this EMT instant's day (EMT days begin at 00:00 UTC). */
public fun EmtInstant.toUtcLocalDate(): LocalDate = toLocalDateTime(TimeZone.UTC).date
