package com.earthmetrictime.datetime

import com.earthmetrictime.EmtInstant
import kotlinx.datetime.LocalDate
import kotlinx.datetime.LocalDateTime
import kotlinx.datetime.TimeZone
import kotlin.test.Test
import kotlin.test.assertEquals

class KotlinxDatetimeTest {
    private val t = EmtInstant.parse("2026@346.534")
    private val chicago = TimeZone.of("America/Chicago")

    @Test
    fun localDateTimeBothWays() {
        val local = LocalDateTime(2026, 12, 10, 6, 48, 57, 600_000_000)
        assertEquals(local, t.toLocalDateTime(chicago))
        assertEquals(t, local.toEmtInstant(chicago))
        assertEquals(LocalDateTime(2026, 12, 10, 12, 48, 57, 600_000_000), t.toLocalDateTime(TimeZone.UTC))
    }

    @Test
    fun dates() {
        assertEquals(LocalDate(2026, 12, 10), t.toUtcLocalDate())
        assertEquals("2026@346.250", LocalDate(2026, 12, 10).atStartOfDayInEmt(chicago).formatStamp(3))
        // 1 January 2027 is still week-year 2026.
        assertEquals("2026@368", LocalDate(2027, 1, 1).atStartOfDayInEmt(TimeZone.UTC).formatDate())
        assertEquals(LocalDate(2027, 1, 1), EmtInstant.parse("2026@368.999").toUtcLocalDate())
    }
}
