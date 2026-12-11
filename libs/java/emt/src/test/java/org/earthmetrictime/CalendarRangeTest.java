package org.earthmetrictime;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertThrows;

import java.time.DateTimeException;
import org.junit.jupiter.api.Test;

class CalendarRangeTest {
    /** Regression: yearLength asked the range-checked yearStart for the next year, so the last
     *  week-year yearStart accepts (1 000 000 010) had no length. Values from reference/emt_ref.py. */
    @Test
    void theLastWeekYearsInRangeHaveALength() {
        assertEquals(365241784128L, EmtCalendar.yearStart(1_000_000_010L));
        assertEquals(364, EmtCalendar.yearLength(1_000_000_010L));
        assertFalse(EmtCalendar.isLongYear(1_000_000_010L));
        assertEquals(-365243223180L, EmtCalendar.yearStart(-1_000_000_010L));
        assertEquals(364, EmtCalendar.yearLength(-1_000_000_010L));
        assertThrows(DateTimeException.class, () -> EmtCalendar.yearLength(1_000_000_011L));
        assertThrows(DateTimeException.class, () -> EmtCalendar.yearLength(-1_000_000_011L));
    }
}
