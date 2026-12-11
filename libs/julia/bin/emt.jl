# emt: converts between Unix nanoseconds and Earth Metric Time.
#
#   julia --project=libs/julia libs/julia/bin/emt.jl now|format|parse|time|words|batch [-p N] [-form F] [-style S] [ARG]
#
# Forms: stamp, date, restricted, url, short, time, clock, mjd. `words` writes a stamp (or
# `now`) in words; styles: quarter (default), season, year, week, moon, day, display. `batch` answers the
# tab-separated protocol shared by every language's tool, one request per line.
using EarthMetricTime

integer(s) = occursin(r"\A-?[0-9]+\z", s) ? parse(Int128, s) : throw(ArgumentError("not an integer"))

function fmt(t::EMTInstant, form, p)
    form == "stamp" && return stamp(t, p)
    form == "date" && return datestamp(t)
    form == "restricted" && return restricted(t, p)
    form == "url" && return urlstamp(t, p)
    form == "short" && return shortstamp(t, p)
    form == "time" && return timeofday(t, p)
    form == "clock" && return clockface(t, p)
    form == "mjd" && return mjd(t, p)
    throw(ArgumentError("unknown form"))
end

function request(line)
    p = split(line, '\t')
    op = p[1]
    if op == "format" && length(p) == 4
        return fmt(EMTInstant(unix_ns=integer(p[4])), p[2], integer(p[3]))
    elseif op == "parse" && length(p) == 2
        return string(parse(EMTInstant, p[2]).unix_ns)
    elseif op == "parseurl" && length(p) == 2
        return string(parseurl(p[2]).unix_ns)
    elseif op == "time" && length(p) == 2
        return string(parsetime(p[2]))
    elseif op == "fields" && length(p) == 2
        f = fields(EMTInstant(unix_ns=integer(p[2])))
        return join((f.week_year, f.day, f.ns_of_day, f.weekday, f.week, f.quarter, Int(f.leap_week), Int(f.long_year), f.mjd_day), ' ')
    elseif op == "duration" && length(p) == 4
        return formatduration(integer(p[4]); unit=Dict("d" => :d, "dd" => :dd, "cd" => :cd, "md" => :md, "ud" => :ud)[p[2]], precision=integer(p[3]))
    elseif op == "parseduration" && length(p) == 2
        return string(Int64(parseduration(p[2])))   # the shared protocol answers in int64 nanoseconds
    elseif op == "spoken" && length(p) == 2
        return spoken(integer(p[2]))
    elseif op == "plusyears" && length(p) == 4
        return string(plusyears(EMTInstant(unix_ns=integer(p[2])), integer(p[3]); overflow=Dict("clamp" => :clamp, "error" => :error)[p[4]]).unix_ns)
    end
    throw(ArgumentError("bad request"))
end

function main(args)
    precision, form, style, rest = -1, "stamp", "quarter", String[]
    k = 2
    while k <= length(args)
        if args[k] in ("-p", "--p") && k < length(args)
            precision = parse(Int, args[k+1]); k += 1
        elseif args[k] in ("-form", "--form") && k < length(args)
            form = args[k+1]; k += 1
        elseif args[k] in ("-style", "--style") && k < length(args)
            style = args[k+1]; k += 1
        else
            push!(rest, args[k])
        end
        k += 1
    end
    precision < 0 && (precision = form in ("time", "clock", "short") ? 3 : 5)
    cmd = isempty(args) ? "" : args[1]
    if cmd == "now" && isempty(rest)
        println(fmt(emtnow(), form, precision))
    elseif cmd == "format" && length(rest) == 1
        println(fmt(EMTInstant(unix_ns=integer(rest[1])), form, precision))
    elseif cmd == "parse" && length(rest) == 1
        println(parse(EMTInstant, rest[1]).unix_ns)
    elseif cmd == "time" && length(rest) == 1
        println(parsetime(rest[1]))
    elseif cmd == "words" && length(rest) == 1
        t = rest[1] == "now" ? emtnow() : parse(EMTInstant, rest[1])
        println(words(t; style=Symbol(style)))
    elseif cmd == "batch" && isempty(rest)
        out = IOBuffer()
        for line in eachline(stdin)
            answer = try request(line) catch; "ERR" end
            println(out, answer)
        end
        write(stdout, take!(out))
    else
        println(stderr, "usage: emt.jl now|format|parse|time|words|batch [-p N] [-form F] [-style S] [ARG]")
        return 2
    end
    return 0
end

exit(main(ARGS))
