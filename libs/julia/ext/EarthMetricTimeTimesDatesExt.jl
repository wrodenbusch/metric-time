# Conversions with TimesDates.TimeDate, which has nanosecond resolution. Loaded
# automatically when both packages are in the session.
module EarthMetricTimeTimesDatesExt

using EarthMetricTime, TimesDates, Dates

"    EMTInstant(td::TimeDate)\n\nExact: a `TimeDate` is a `Date` plus a nanosecond-resolution `Time`, taken as UTC."
function EarthMetricTime.EMTInstant(td::TimesDates.TimeDate)
    day = Dates.value(Date(td)) - Dates.value(Date(1970))
    return EMTInstant(unix_ns=Int128(day) * EarthMetricTime.NANOS_PER_DAY + Dates.value(Time(td)))
end

"    TimeDate(t::EMTInstant)\n\nExact, to the nanosecond."
TimesDates.TimeDate(t::EMTInstant) = TimesDates.TimeDate(Date(t), Time(Dates.Nanosecond(t.ns_of_day)))

end
