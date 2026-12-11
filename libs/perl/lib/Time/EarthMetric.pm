package Time::EarthMetric;

use 5.010;
use strict;
use warnings;
use Carp qw(croak);
use Exporter qw(import);

our $VERSION = '0.1';

our @EXPORT_OK = qw(
    parse_time format_time_of_day format_duration parse_duration spoken
    year_start year_length is_long_year
    looks_like_stamp
    ordinal labels words parse_words nth_weekday_of_quarter nth_weekday_of_year
    duration_words parse_duration_words
    DAY DECIDAY CENTIDAY MILLIDAY MICRODAY UNITS
);
our %EXPORT_TAGS = (units => [qw(DAY DECIDAY CENTIDAY MILLIDAY MICRODAY UNITS)]);

use constant {
    NS_PER_DAY          => 86_400_000_000_000,
    MJD_UNIX_EPOCH      => 40_587,
    MAX_FRACTION_DIGITS => 18,
    # The named units of duration (SPEC section 3b), in integer nanoseconds.
    DAY                 => 86_400_000_000_000,    # d
    DECIDAY             => 8_640_000_000_000,     # dd   2 h 24 min
    CENTIDAY            => 864_000_000_000,       # cd   14 min 24 s
    MILLIDAY            => 86_400_000_000,        # md   86.4 s
    MICRODAY            => 86_400_000,            # ud   0.0864 s
    _UNIX_DAY           => 0,
    _NS_OF_DAY          => 1,
    _WEEK_YEAR          => 2,
    _DAY                => 3,
    # Week-years are limited to nine digits so that every intermediate value stays
    # far inside a signed 64-bit integer.
    _MAX_YEAR           => 999_999_999,
};

# Numeric comparison (<=>, ==, <, ...) orders instants. String operators (eq, ne, cmp, lt, ...)
# are not overloaded: they compare the stringified five-digit stamps, so that
# is($t, '2026@346.53400') and grep { $_ eq $str } work as they do for any string.
use overload
    '""'  => sub { $_[0]->stamp },
    '<=>' => sub { my ($a, $b, $swap) = @_; my $r = _cmp($a, $b); $swap ? -$r : $r },
    '==' => sub { _cmp($_[0], $_[1]) == 0 },
    '!=' => sub { _cmp($_[0], $_[1]) != 0 },
    'bool' => sub { 1 },
    fallback => 1;

# The five units, largest first: ([name, symbol, nanoseconds], ...).
use constant UNITS => (
    ['DAY', 'd', DAY], ['DECIDAY', 'dd', DECIDAY], ['CENTIDAY', 'cd', CENTIDAY],
    ['MILLIDAY', 'md', MILLIDAY], ['MICRODAY', 'ud', MICRODAY],
);

croak 'Time::EarthMetric needs a perl with 64-bit integers'
    unless ~0 > 4_294_967_295;

# ---------- integer helpers: FLOOR division, never floating point ----------

# floor($a / $b) and the matching non-negative remainder, for $b > 0.
sub _fdivmod {
    use integer;
    my ($a, $b) = @_;
    my $q = $a / $b;
    my $r = $a - $q * $b;
    if ($r < 0) { $q -= 1; $r += $b }
    return ($q, $r);
}

sub _fdiv { return (_fdivmod(@_))[0] }

sub _is_int {
    my ($v) = @_;
    return defined $v && !ref $v && $v =~ /\A-?[0-9]{1,18}\z/;
}

sub _int_arg {
    my ($v, $what) = @_;
    croak "$what must be an integer" unless _is_int($v);
    return 0 + $v;
}

# Any integer count of nanoseconds (native integer, decimal string or Math::BigInt)
# -> (whole days, nanoseconds of day), floored.
sub _split_ns {
    my ($ns) = @_;
    croak 'nanoseconds undefined' unless defined $ns;
    if (!ref $ns) {
        if ($ns =~ /\A-?[0-9]{1,18}\z/) {
            return _fdivmod(0 + $ns, NS_PER_DAY);
        }
        croak "not an integer count of nanoseconds: '$ns'"
            unless $ns =~ /\A-?[0-9]+\z/;
    }
    require Math::BigInt;
    my $big = ref $ns ? $ns->copy : Math::BigInt->new($ns);
    croak 'not an integer count of nanoseconds' if !$big->isa('Math::BigInt') || $big->is_nan || $big->is_inf;
    my ($q, $r) = $big->bdiv(NS_PER_DAY);    # Math::BigInt::bdiv floors
    croak 'instant out of range' if $q->length > 12;
    return (0 + $q->bstr, 0 + $r->bstr);
}

# ---------- calendar arithmetic ----------

sub _days_from_civil {
    use integer;
    my ($y, $m, $d) = @_;
    $y -= 1 if $m <= 2;
    my $era = _fdiv($y, 400);
    my $yoe = $y - $era * 400;
    my $doy = (153 * ($m + ($m > 2 ? -3 : 9)) + 2) / 5 + $d - 1;
    my $doe = $yoe * 365 + $yoe / 4 - $yoe / 100 + $doy;
    return $era * 146097 + $doe - 719468;
}

sub _civil_year {
    use integer;
    my ($unix_day) = @_;
    my $z   = $unix_day + 719468;
    my $era = _fdiv($z, 146097);
    my $doe = $z - $era * 146097;
    my $yoe = ($doe - $doe / 1460 + $doe / 36524 - $doe / 146096) / 365;
    my $doy = $doe - (365 * $yoe + $yoe / 4 - $yoe / 100);
    my $mp  = (5 * $doy + 2) / 153;
    my $m   = $mp + ($mp < 10 ? 3 : -9);
    return $yoe + $era * 400 + ($m <= 2 ? 1 : 0);
}

sub _weekday_of_unix_day { return (_fdivmod($_[0] + 3, 7))[1] }

sub _check_year {
    my ($y) = @_;
    $y = _int_arg($y, 'week_year');
    croak 'week_year out of range' if $y > _MAX_YEAR || $y < -_MAX_YEAR();
    return $y;
}

sub _year_start {
    my ($week_year) = @_;
    my $jan4 = _days_from_civil($week_year, 1, 4);
    return $jan4 - _weekday_of_unix_day($jan4);
}

# The first and last Unix day of the supported week-years, so that every instant that can be
# constructed can also be formatted.
my $MIN_UNIX_DAY = _year_start(-_MAX_YEAR());
my $MAX_UNIX_DAY = _year_start(_MAX_YEAR + 1) - 1;

# Unix day of day 0 of a week-year: the Monday of the week containing 4 January.
sub year_start { return _year_start(_check_year($_[0])) }

sub year_length {
    my $week_year = _check_year($_[0]);
    return _year_start($week_year + 1) - _year_start($week_year);
}

sub is_long_year { return year_length($_[0]) == 371 ? 1 : 0 }

# ---------- constructors ----------

sub _new {
    my ($class, $unix_day, $ns_of_day) = @_;
    $class = ref $class if ref $class;
    croak 'instant out of range' if $unix_day > $MAX_UNIX_DAY || $unix_day < $MIN_UNIX_DAY;
    return bless [$unix_day, $ns_of_day], $class;
}

sub from_unix_ns {
    my ($class, $ns) = @_;
    return $class->_new(_split_ns($ns));
}

sub from_unix_day {
    my ($class, $unix_day, $ns_of_day) = @_;
    $unix_day  = _int_arg($unix_day, 'unix_day');
    $ns_of_day = _int_arg($ns_of_day // 0, 'ns_of_day');
    croak 'time of day out of range' if $ns_of_day < 0 || $ns_of_day >= NS_PER_DAY;
    return $class->_new($unix_day, $ns_of_day);
}

# Whole POSIX seconds plus nanoseconds (0 .. 999_999_999). Never pass a fractional epoch.
sub from_epoch {
    my ($class, $seconds, $nanoseconds) = @_;
    $seconds     = _int_arg($seconds,          'seconds');
    $nanoseconds = _int_arg($nanoseconds // 0, 'nanoseconds');
    croak 'nanoseconds out of range' if $nanoseconds < 0 || $nanoseconds > 999_999_999;
    croak 'instant out of range' if $seconds > 86_400 * ($MAX_UNIX_DAY + 1) || $seconds < 86_400 * $MIN_UNIX_DAY;
    my ($day, $sod) = _fdivmod($seconds, 86_400);
    return $class->_new($day, $sod * 1_000_000_000 + $nanoseconds);
}

sub from_epoch_ms {
    my ($class, $ms) = @_;
    my ($s, $r) = _fdivmod(_int_arg($ms, 'milliseconds'), 1000);
    return $class->from_epoch($s, $r * 1_000_000);
}

sub from_fields {
    my ($class, $week_year, $day, $ns_of_day) = @_;
    $week_year = _check_year($week_year);
    $day       = _int_arg($day,            'day');
    $ns_of_day = _int_arg($ns_of_day // 0, 'ns_of_day');
    croak 'day out of range for year' if $day < 0 || $day >= year_length($week_year);
    croak 'time of day out of range'  if $ns_of_day < 0 || $ns_of_day >= NS_PER_DAY;
    return $class->_new(year_start($week_year) + $day, $ns_of_day);
}

sub from_mjd_day {
    my ($class, $mjd_day, $ns_of_day) = @_;
    return $class->from_unix_day(_int_arg($mjd_day, 'mjd_day') - MJD_UNIX_EPOCH, $ns_of_day);
}

# The current instant, read once from the system clock as integers (microsecond resolution).
sub now {
    my ($class) = @_;
    require Time::HiRes;
    my ($s, $us) = Time::HiRes::gettimeofday();
    return $class->from_epoch($s, $us * 1000);
}

# ---------- fields ----------

sub unix_day  { return $_[0][_UNIX_DAY] }
sub ns_of_day { return $_[0][_NS_OF_DAY] }
sub mjd_day   { return $_[0][_UNIX_DAY] + MJD_UNIX_EPOCH }
sub weekday   { return _weekday_of_unix_day($_[0][_UNIX_DAY]) }

sub _resolve {
    my ($self) = @_;
    return if defined $self->[_WEEK_YEAR];
    my $unix_day = $self->[_UNIX_DAY];
    my $wy = _civil_year($unix_day - _weekday_of_unix_day($unix_day) + 3);
    $self->[_WEEK_YEAR] = $wy;
    $self->[_DAY]       = $unix_day - _year_start($wy);
    return;
}

sub week_year { $_[0]->_resolve; return $_[0][_WEEK_YEAR] }
sub day       { $_[0]->_resolve; return $_[0][_DAY] }
sub week      { return _fdiv($_[0]->day, 7) }
sub quarter   { return _fdiv($_[0]->day, 91) }
sub leap_week { return $_[0]->day >= 364 ? 1 : 0 }
sub long_year { return is_long_year($_[0]->week_year) }

sub iso_week    { return $_[0]->week + 1 }
sub iso_weekday { return $_[0]->weekday + 1 }

sub fields {
    my ($self) = @_;
    return {
        map { $_ => $self->$_ }
            qw(week_year day ns_of_day weekday week quarter leap_week long_year mjd_day)
    };
}

# Whole POSIX seconds (floored) and the nanoseconds within that second.
sub epoch {
    my ($self) = @_;
    return $self->[_UNIX_DAY] * 86_400 + _fdiv($self->[_NS_OF_DAY], 1_000_000_000);
}
sub nanosecond { return (_fdivmod($_[0][_NS_OF_DAY], 1_000_000_000))[1] }

# Milliseconds since the Unix epoch, floored: a native integer when it fits comfortably in
# 64 bits (within about 290 000 years of 1970), otherwise a Math::BigInt, so it is always exact.
sub epoch_ms {
    my ($self) = @_;
    my ($day, $ms) = ($self->[_UNIX_DAY], _fdiv($self->[_NS_OF_DAY], 1_000_000));
    return $day * 86_400_000 + $ms if $day > -106_000_000 && $day < 106_000_000;
    require Math::BigInt;
    return Math::BigInt->new($day)->bmul(86_400_000)->badd($ms);
}

# Nanoseconds since the Unix epoch as a decimal string (it overflows 64 bits beyond
# about the years 1678-2262, so it is never returned as a native number).
sub unix_ns {
    my ($self) = @_;
    my ($day, $ns) = @$self[_UNIX_DAY, _NS_OF_DAY];
    return '' . ($day * NS_PER_DAY + $ns) if $day > -106_000 && $day < 106_000;
    return $self->unix_ns_bigint->bstr;
}

sub unix_ns_bigint {
    my ($self) = @_;
    require Math::BigInt;
    return Math::BigInt->new($self->[_UNIX_DAY])->bmul(NS_PER_DAY)->badd($self->[_NS_OF_DAY]);
}

# ---------- comparison and arithmetic ----------

sub _cmp {
    my ($a, $b) = @_;
    croak 'can only compare a Time::EarthMetric with another one'
        unless ref $b && eval { $b->isa(__PACKAGE__) };
    return $a->[_UNIX_DAY] <=> $b->[_UNIX_DAY] || $a->[_NS_OF_DAY] <=> $b->[_NS_OF_DAY];
}

sub compare { return _cmp(@_) }

sub plus_ns {
    my ($self, $ns) = @_;
    my ($days, $rem) = _split_ns($ns);
    my ($carry, $nsod) = _fdivmod($self->[_NS_OF_DAY] + $rem, NS_PER_DAY);
    return $self->_new($self->[_UNIX_DAY] + $days + $carry, $nsod);
}

sub plus_days {
    my ($self, $n) = @_;
    return $self->_new($self->[_UNIX_DAY] + _int_arg($n, 'days'), $self->[_NS_OF_DAY]);
}

sub plus_weeks {
    my ($self, $n) = @_;
    $n = _int_arg($n, 'weeks');
    croak 'instant out of range' if abs($n) > 1_000_000_000_000;    # far beyond any week-year, and 7n stays an integer
    return $self->plus_days(7 * $n);
}

# Same day number $n week-years on. A leap-week day (364-370) landing in a short year
# clamps to day 363, or dies with overflow => 'error'.
sub plus_years {
    my ($self, $n, %opt) = @_;
    my $mode = $opt{overflow} // 'clamp';
    croak "overflow must be 'clamp' or 'error'" unless $mode eq 'clamp' || $mode eq 'error';
    my $y   = _check_year($self->week_year + _int_arg($n, 'years'));
    my $day = $self->day;
    if ($day >= year_length($y)) {
        croak 'no such day in target year' if $mode ne 'clamp';
        $day = 363;
    }
    return $self->_new(year_start($y) + $day, $self->[_NS_OF_DAY]);
}

# $self - $other in nanoseconds: a native integer when it fits comfortably in 64 bits
# (under about 290 years), otherwise a Math::BigInt.
sub diff_ns {
    my ($self, $other) = @_;
    croak 'diff_ns needs a Time::EarthMetric' unless ref $other && eval { $other->isa(__PACKAGE__) };
    my $dd = $self->[_UNIX_DAY] - $other->[_UNIX_DAY];
    my $dn = $self->[_NS_OF_DAY] - $other->[_NS_OF_DAY];
    return $dd * NS_PER_DAY + $dn if $dd > -106_000 && $dd < 106_000;
    require Math::BigInt;
    return Math::BigInt->new($dd)->bmul(NS_PER_DAY)->badd($dn);
}

# ---------- formatting (fractions are TRUNCATED, never rounded) ----------

sub _precision {
    my ($p, $default, $min) = @_;
    $p //= $default;
    croak 'precision must be an integer' unless _is_int($p);
    croak "precision must be between $min and " . MAX_FRACTION_DIGITS
        if $p < $min || $p > MAX_FRACTION_DIGITS;
    return 0 + $p;
}

# The first $precision decimal digits of $num / $den (0 <= $num < $den), by long division.
sub _digits {
    use integer;
    my ($num, $den, $precision) = @_;
    my $out = '';
    for (1 .. $precision) {
        $num *= 10;
        my $d = $num / $den;
        $out .= $d;
        $num -= $d * $den;
    }
    return $out;
}

sub _frac_digits { return _digits($_[0], NS_PER_DAY, $_[1]) }

sub _fmt_year {
    my ($y) = @_;
    return ($y < 0 ? '-' : '') . sprintf('%04d', abs $y);
}

sub _stamp {
    my ($self, $precision, $sep) = @_;
    my $s = _fmt_year($self->week_year) . $sep . sprintf('%03d', $self->day);
    $s .= '.' . _frac_digits($self->[_NS_OF_DAY], $precision) if $precision;
    return $s;
}

sub stamp      { return $_[0]->_stamp(_precision($_[1], 5, 0), '@') }
sub date       { return $_[0]->_stamp(0, '@') }
sub restricted { return $_[0]->_stamp(_precision($_[1], 5, 0), 'emt') }
sub url        { return $_[0]->_stamp(_precision($_[1], 5, 0), '%40') }

# '@346.534' - DISPLAY ONLY (week-year implied). Never stored, never parsed.
sub short {
    my ($self, $precision) = @_;
    $precision = _precision($precision, 3, 0);
    my $s = sprintf('@%03d', $self->day);
    $s .= '.' . _frac_digits($self->[_NS_OF_DAY], $precision) if $precision;
    return $s;
}

sub format_time_of_day {
    my ($ns_of_day, $precision) = @_;
    $ns_of_day = _int_arg($ns_of_day, 'ns_of_day');
    croak 'time of day out of range' if $ns_of_day < 0 || $ns_of_day >= NS_PER_DAY;
    croak 'a time alone has at least three digits' if defined $precision && _is_int($precision) && $precision < 3;
    $precision = _precision($precision, 3, 3);
    my $d = _frac_digits($ns_of_day, $precision);
    return substr($d, 0, 3) . ($precision > 3 ? '.' . substr($d, 3) : '') . 'emt';
}

sub time { return format_time_of_day($_[0][_NS_OF_DAY], $_[1]) }

sub clock {
    my ($self, $precision) = @_;
    return '.' . _frac_digits($self->[_NS_OF_DAY], _precision($precision, 3, 1));
}

# 'mjd61384.53412' - the true Modified Julian Date, truncated toward minus infinity.
sub mjd {
    my ($self, $precision) = @_;
    $precision = _precision($precision, 5, 0);
    my $whole = $self->mjd_day;
    my $frac  = _frac_digits($self->[_NS_OF_DAY], $precision);
    my $sign  = '';
    if ($whole < 0) {
        # value = whole + 0.frac with whole negative: write |value|.
        $sign  = '-';
        $whole = -$whole;
        if ($frac =~ /[1-9]/) {
            $whole -= 1;
            # ten's complement of the digit string: 10**precision - frac
            (my $nines = $frac) =~ tr/0-9/9876543210/;
            my @d = split //, $nines;
            for (my $i = $#d; $i >= 0; $i--) {
                if ($d[$i] == 9) { $d[$i] = 0 }
                else             { $d[$i]++; last }
            }
            $frac = join '', @d;
        }
    }
    return "mjd$sign$whole" . ($precision ? ".$frac" : '');
}

# ---------- parsing (strict) ----------

# 0.DIGITS of a day in nanoseconds: (floor, exact, up_ok, down_ok).
#   exact    the value is a whole number of nanoseconds
#   up_ok    floor + 1 still lies inside the interval [0.DIGITS, 0.DIGITS + 10**-len) day
#   down_ok  the same for the mirrored interval of a negative day count
# Up to 11 digits the value is always exact (10**11 divides the nanoseconds in a day) and
# native integers suffice; from 12 digits the product needs Math::BigInt.
sub _frac_parts {
    my ($digits) = @_;
    return (0, 1, 1, 1) unless defined $digits && length $digits;
    my $len = length $digits;
    if ($len <= 11) {
        use integer;
        return ($digits * (NS_PER_DAY / (10**$len)), 1, 1, 1);
    }
    require Math::BigInt;
    my $scale = Math::BigInt->new('1' . ('0' x $len));
    my ($q, $r) = Math::BigInt->new($digits)->bmul(NS_PER_DAY)->bdiv($scale);
    return (0 + $q->bstr, 1, 1, 1) if $r->is_zero;
    my $up_ok   = $r->copy->badd(NS_PER_DAY)->bcmp($scale) > 0 ? 1 : 0;    # scale - r < day
    my $down_ok = $r->bcmp(NS_PER_DAY) < 0 ? 1 : 0;                        # r < day
    return (0 + $q->bstr, 0, $up_ok, $down_ok);
}

# The earliest whole nanosecond inside the interval a fraction names; if the interval is
# narrower than a nanosecond and holds none, the floor of its start (SPEC section 3).
sub _frac_to_ns {
    my ($floor, $exact, $up_ok) = _frac_parts($_[0]);
    return $floor + (!$exact && $up_ok ? 1 : 0);
}

sub parse {
    my ($class, $s) = @_;
    croak 'not an Earth Metric Time string: undef' unless defined $s;
    croak 'not an Earth Metric Time string' if ref $s;
    if ($s =~ /\A(-?)([0-9]{4,})(?:\@|emt)([0-9]{3})(?:\.([0-9]{1,18}))?\z/) {
        my ($sign, $y, $d, $f) = ($1, $2, $3, $4);
        croak "non-canonical year in '$s'" if length($y) > 4 && substr($y, 0, 1) eq '0';
        croak "week_year out of range in '$s'" if length($y) > 9;
        croak "non-canonical year in '$s'" if $sign && $y == 0;
        my $week_year = $sign ? -$y : 0 + $y;
        croak "day out of range for year in '$s'" if $d >= year_length($week_year);
        return $class->_new(year_start($week_year) + $d, _frac_to_ns($f));
    }
    if ($s =~ /\A(?:mjd|MJD ?)(-?)([0-9]+)(?:\.([0-9]{1,18}))?\z/) {
        my ($sign, $n, $f) = ($1, $2, $3 // '');
        croak "non-canonical day count in '$s'" if length($n) > 1 && substr($n, 0, 1) eq '0';
        croak "day count out of range in '$s'" if length($n) > 12;
        $n = 0 + $n;
        if (!$sign) {
            return $class->_new($n - MJD_UNIX_EPOCH, _frac_to_ns($f));
        }
        croak "negative zero in '$s'" if $n == 0 && $f !~ /[1-9]/;
        # The value is -(n + 0.f) days and names the interval [-(n + 0.f), -(n + 0.f) + 10**-len).
        # Its earliest nanosecond is -(n days + floor) when that is exact or still inside;
        # otherwise the floor of the start, -(n days + floor + 1).
        my ($floor, $exact, undef, $down_ok) = _frac_parts($f);
        my $ns = $floor + ($exact || $down_ok ? 0 : 1);
        return $class->_new(-$n - MJD_UNIX_EPOCH, 0) if $ns == 0;
        return $class->_new(-$n - 1 - MJD_UNIX_EPOCH, NS_PER_DAY - $ns);
    }
    croak "not an Earth Metric Time string: '$s'";
}

# Accepts the '%40' spelling used inside URLs as well as '@'.
sub parse_url {
    my ($class, $s) = @_;
    croak 'not an Earth Metric Time string: undef' unless defined $s;
    (my $t = $s) =~ s/%40/\@/;    # first occurrence only
    return $class->parse($t);
}

# '534emt', '534.12emt', '534 EMT' -> nanoseconds of day. A time alone is not an instant.
sub parse_time {
    my $s = @_ > 1 ? $_[1] : $_[0];    # function or class method
    croak 'not an Earth Metric Time time of day: undef' unless defined $s;
    croak "not an Earth Metric Time time of day: '$s'"
        unless !ref $s && $s =~ /\A([0-9]{3})(?:\.([0-9]{1,15}))?(?:emt| EMT)\z/;
    return _frac_to_ns($1 . ($2 // ''));
}

# True when the whole string has the shape of a stamp (SPEC section 4: use this to keep
# stamps out of e-mail / user@host handling). It does not check that the day exists.
sub looks_like_stamp {
    my $s = @_ > 1 ? $_[1] : $_[0];
    return defined $s && !ref $s && $s =~ /\A-?[0-9]{4,}\@[0-9]{3}(?:\.[0-9]{1,18})?\z/ ? 1 : 0;
}

# ---------- durations ----------

my %UNIT_DIGITS = ('d' => 0, 'dd' => 1, 'cd' => 2, 'md' => 3, 'ud' => 6, "\x{b5}d" => 6, "\xc2\xb5d" => 6);

# Decimal days ('0.062d'), decidays ('dd'), centidays ('cd'), millidays ('62.500md') or
# microdays ('ud'), truncated toward zero. The default output (days, 3 digits) is unchanged.
sub format_duration {
    shift if @_ && defined $_[0] && !ref $_[0] && $_[0] eq __PACKAGE__;
    my ($ns, $unit, $precision) = @_;
    $unit //= 'd';
    croak "unknown duration unit '$unit'" unless exists $UNIT_DIGITS{$unit};
    my $shift = $UNIT_DIGITS{$unit};
    $precision //= 3;
    croak 'precision must be an integer' unless _is_int($precision);
    croak 'precision must be between 0 and ' . MAX_FRACTION_DIGITS
        if $precision < 0 || $precision > MAX_FRACTION_DIGITS;
    my $suffix = $shift == 6 ? 'ud' : $unit;

    my ($negative, $whole, $frac);
    if (_is_int($ns)) {
        $negative = $ns < 0;
        my ($days, $rem) = _fdivmod(abs(0 + $ns), NS_PER_DAY);
        # the decimal expansion of rem/day: its first $shift digits belong to the whole part
        my $digits = _frac_digits($rem, $shift + $precision);
        $whole = $days . substr($digits, 0, $shift);
        $frac  = substr($digits, $shift);
        $whole =~ s/\A0+(?=[0-9])//;
    }
    else {
        croak 'duration must be an integer count of nanoseconds'
            unless defined $ns && (ref $ns || $ns =~ /\A-?[0-9]+\z/);
        require Math::BigInt;
        my $big = ref $ns ? $ns->copy : Math::BigInt->new($ns);
        croak 'duration must be an integer count of nanoseconds'
            if !$big->isa('Math::BigInt') || $big->is_nan || $big->is_inf;
        $negative = $big->is_neg;
        my $scale = Math::BigInt->new(10)->bpow($shift + $precision);
        my $units = $big->babs->bmul($scale)->bdiv(NS_PER_DAY);
        my $str   = $units->bstr;
        $str = ('0' x ($precision + 1 - length $str)) . $str if length($str) <= $precision;
        $whole = substr($str, 0, length($str) - $precision);
        $frac  = substr($str, length($str) - $precision);
    }
    my $nonzero = ($whole . $frac) =~ /[1-9]/;
    return ($negative && $nonzero ? '-' : '') . $whole . ($precision ? ".$frac" : '') . $suffix;
}

# '0.0625d', '2cd', '62.5md', '10ud', '-1.5d' -> signed nanoseconds. The same rule as for instants,
# applied to the magnitude: the smallest magnitude inside the written interval, else truncated
# toward zero; so format_duration(parse_duration($s)) eq $s, and 14 fraction digits of a day
# carry a nanosecond duration exactly. Strict: no whitespace, no leading zeros beyond a single
# 0, at most 18 fraction digits. The micro sign is accepted as the character U+00B5 or as its
# UTF-8 bytes. Returns a native integer when the result has at most 18 digits, otherwise a
# Math::BigInt.
sub parse_duration {
    my $s = @_ > 1 ? $_[1] : $_[0];    # function or class method
    croak 'not an Earth Metric Time duration: undef' unless defined $s;
    croak "not an Earth Metric Time duration: '$s'"
        unless !ref $s && $s =~ /\A(-?)([0-9]+)(?:\.([0-9]{1,18}))?(d|dd|cd|md|ud|\x{b5}d|\xc2\xb5d)\z/;
    my ($sign, $n, $f, $unit) = ($1, $2, $3 // '', $4);
    croak "non-canonical duration: '$s'" if length($n) > 1 && substr($n, 0, 1) eq '0';
    require Math::BigInt;
    my $units = Math::BigInt->new($n . $f);
    my $scale = Math::BigInt->new('1' . ('0' x ($UNIT_DIGITS{$unit} + length $f)));
    my ($ns, $rem) = $units->copy->bmul(NS_PER_DAY)->bdiv($scale);    # floor of the interval start
    # the ceiling is inside the interval exactly when scale - rem < one day's worth of nanoseconds
    $ns->binc if !$rem->is_zero && $rem->copy->badd(NS_PER_DAY)->bcmp($scale) > 0;
    $ns->bneg if $sign && !$ns->is_zero;
    return $ns->length <= 18 ? 0 + $ns->bstr : $ns;
}

# ---------- durations in words (SPEC section 3b) ----------

my %DW_FORMAL = (d => ['day', 'days'], dd => ['deciday', 'decidays'], cd => ['centiday', 'centidays'],
                 md => ['milliday', 'millidays'], ud => ['microday', 'microdays']);
my %DW_SHORT  = (d => ['day', 'days'], dd => ['deci', 'deci'], cd => ['centi', 'centi'],
                 md => ['milli', 'milli'], ud => ['micro', 'micro']);
# word -> [symbol, 'one' | 'many' | 'any']
my %DW_WORDS;
for my $sym (qw(d dd cd md ud)) {
    for my $names ($DW_FORMAL{$sym}, $DW_SHORT{$sym}) {
        $DW_WORDS{ $names->[0] } //= [$sym, 'one'];
        $DW_WORDS{ $names->[1] } = [$sym, $names->[1] ne $names->[0] ? 'many' : 'any'];
    }
}

# The largest unit of which the duration holds at least one whole; microdays below that.
sub _auto_unit {
    my ($ns) = @_;
    my $mag;
    if (_is_int($ns)) { $mag = abs(0 + $ns) }
    else {
        croak 'duration must be an integer count of nanoseconds'
            unless defined $ns && (ref $ns || $ns =~ /\A-?[0-9]+\z/);
        require Math::BigInt;
        $mag = (ref $ns ? $ns->copy : Math::BigInt->new($ns))->babs;
        return 'd' if $mag->bcmp(DAY) >= 0;    # beyond 18 digits: always days
        $mag = 0 + $mag->bstr;
    }
    for my $u (UNITS) {
        return $u->[1] if $mag >= $u->[2];
    }
    return 'ud';
}

# '2 centi' (style 'short', the default) or '2 centidays' (style 'formal'). The number is exactly
# format_duration's number (truncated toward zero, $precision decimals, default 0); the name is
# singular only when that number is exactly 1 or -1. Unit 'auto' (the default) picks the largest
# unit with a whole count of at least 1: 30 minutes is '2 centi'.
sub duration_words {
    shift if @_ && defined $_[0] && !ref $_[0] && $_[0] eq __PACKAGE__;
    my ($ns, $unit, $style, $precision) = @_;
    $unit  //= 'auto';
    $style //= 'short';
    $precision //= 0;
    my $table = $style eq 'short' ? \%DW_SHORT : $style eq 'formal' ? \%DW_FORMAL : croak "unknown style '$style'";
    $unit = _auto_unit($ns) if $unit eq 'auto';
    $unit = 'ud' if exists $UNIT_DIGITS{$unit} && $UNIT_DIGITS{$unit} == 6;
    croak "unknown duration unit '$unit'" unless $table->{$unit};
    my $num = format_duration($ns, $unit, $precision);
    substr($num, -length $unit) = '';
    (my $mag = $num) =~ s/\A-//;
    return "$num " . $table->{$unit}[ $mag eq '1' ? 0 : 1 ];
}

# Strict inverse of duration_words: '2 centi', '1 deciday', '0.5 days' -> signed nanoseconds (the
# same earliest-instant rule and return type as parse_duration). Lower case, one space; a singular
# name only with the number exactly 1 or -1, a plural name never with it.
sub parse_duration_words {
    my $s = @_ > 1 ? $_[1] : $_[0];    # function or class method
    croak 'not an Earth Metric Time duration in words: undef' unless defined $s;
    croak "not an Earth Metric Time duration in words: '$s'"
        unless !ref $s && $s =~ /\A(-?[0-9]+(?:\.[0-9]{1,18})?) ([a-z]+)\z/ && $DW_WORDS{$2};
    my ($num, $word) = ($1, $2);
    my ($sym, $number) = @{ $DW_WORDS{$word} };
    (my $mag = $num) =~ s/\A-//;
    croak "singular unit name needs the number 1: '$s'" if $number eq 'one'  && $mag ne '1';
    croak "plural unit name with the number 1: '$s'"    if $number eq 'many' && $mag eq '1';
    return parse_duration($num . $sym);
}

my @ONES = qw(zero one two three four five six seven eight nine ten eleven twelve thirteen
              fourteen fifteen sixteen seventeen eighteen nineteen);
my @TENS = qw(_ _ twenty thirty forty fifty sixty seventy eighty ninety);

# English spoken form of a three-digit time: 534 -> 'five thirty-four E M T'. As a function it
# takes millidays (0-999); as a method on an instant it speaks that instant's time.
sub spoken {
    my ($m) = @_;
    $m = _fdiv($m->[_NS_OF_DAY], 86_400_000_000) if ref $m && eval { $m->isa(__PACKAGE__) };
    croak 'millidays must be an integer from 0 to 999' unless _is_int($m) && $m >= 0 && $m <= 999;
    my ($h, $r) = _fdivmod(0 + $m, 100);
    my $tail = $r == 0 ? 'hundred'
             : $r < 10 ? "oh $ONES[$r]"
             : $r < 20 ? $ONES[$r]
             :           $TENS[ _fdiv($r, 10) ] . ($r % 10 ? "-$ONES[$r % 10]" : '');
    return "$ONES[$h] $tail E M T";
}

# ---------- dates in words (SPEC section 3a, English) ----------

my @WEEKDAYS = qw(Monday Tuesday Wednesday Thursday Friday Saturday Sunday);
my @SEASONS  = qw(Winter Spring Summer Fall);
my %WEEKDAY_INDEX = map { $WEEKDAYS[$_] => $_ } 0 .. 6;
my %SEASON_INDEX  = (Winter => 0, Spring => 1, Summer => 2, Fall => 3, Autumn => 3);

# 1 -> '1st', 11 -> '11th', 22 -> '22nd'.
sub ordinal {
    my $n = _int_arg(@_ > 1 ? $_[1] : $_[0], 'n');
    my $m = (_fdivmod($n, 100))[1];
    my $suf = $m >= 10 && $m <= 20 ? 'th' : ({ 1 => 'st', 2 => 'nd', 3 => 'rd' }->{ $m % 10 } // 'th');
    return "$n$suf";
}

# (week_year, day, rest...) from a function call, or from an instant when called as a method.
sub _year_day_args {
    my ($first, @rest) = @_;
    if (ref $first && eval { $first->isa(__PACKAGE__) }) {
        return ($first->week_year, $first->day, @rest);
    }
    my @args = @_;
    shift @args if defined $first && !ref $first && $first eq __PACKAGE__;
    my ($week_year, $day, @more) = @args;
    $week_year = _check_year($week_year);
    $day       = _int_arg($day, 'day');
    croak 'day out of range for year' if $day < 0 || $day >= year_length($week_year);
    return ($week_year, $day, @more);
}

# The 1-based display labels of a day (SPEC section 3a), as a hash reference:
# iso_week (1-53), iso_weekday (1 = Monday), quarter_number (1-4) and week_of_quarter (1-13),
# both undef in the leap week, weekday_name and leap_week.
sub labels {
    my ($week_year, $day) = _year_day_args(@_);
    my $leap = $day >= 364 ? 1 : 0;
    return {
        iso_week        => _fdiv($day, 7) + 1,
        iso_weekday     => $day % 7 + 1,
        quarter_number  => $leap ? undef : _fdiv($day, 91) + 1,
        week_of_quarter => $leap ? undef : _fdiv($day % 91, 7) + 1,
        weekday_name    => $WEEKDAYS[ $day % 7 ],
        leap_week       => $leap,
        moon            => $leap ? undef : _fdiv($day, 28) + 1,
        day_of_moon     => $leap ? undef : $day % 28 + 1,
    };
}

sub quarter_number  { return $_[0]->leap_week ? undef : $_[0]->quarter + 1 }
sub week_of_quarter { return $_[0]->leap_week ? undef : _fdiv($_[0]->day % 91, 7) + 1 }
sub moon            { return $_[0]->leap_week ? undef : _fdiv($_[0]->day, 28) + 1 }
sub day_of_moon     { return $_[0]->leap_week ? undef : $_[0]->day % 28 + 1 }
sub weekday_name    { return $WEEKDAYS[ $_[0]->weekday ] }

# The English written-out form. Styles: day, quarter (the default), season, year, week, display.
sub words {
    my ($week_year, $day, $style) = _year_day_args(@_);
    $style //= 'quarter';
    my $L  = labels($week_year, $day);
    my $wd = $L->{weekday_name};
    my $y  = _fmt_year($week_year);
    return sprintf('%s day %03d', $y, $day) if $style eq 'day';
    if ($style eq 'display') {
        return $L->{leap_week} ? "$wd \x{b7} leap week"
                               : "$wd \x{b7} week $L->{iso_week} \x{b7} Q$L->{quarter_number}";
    }
    return "leap $wd $y" if $L->{leap_week} && ($style eq 'quarter' || $style eq 'season' || $style eq 'moon');
    return 'the ' . ordinal($L->{week_of_quarter}) . " $wd of Q$L->{quarter_number} $y" if $style eq 'quarter';
    return 'the ' . ordinal($L->{week_of_quarter}) . " $wd of $SEASONS[$L->{quarter_number} - 1] $y"
        if $style eq 'season';
    return 'the ' . ordinal($L->{iso_week}) . " $wd of $y" if $style eq 'year';
    return "$wd of week $L->{iso_week}, $y" if $style eq 'week';
    return "moon $L->{moon}, day $L->{day_of_moon}, $y" if $style eq 'moon';
    croak "unknown style '$style'";
}

my $W_YEAR = qr/(-?[0-9]{4,})/;
my $W_WD   = qr/(Monday|Tuesday|Wednesday|Thursday|Friday|Saturday|Sunday)/;
my $W_ORD  = qr/([1-9][0-9]?)(st|nd|rd|th)/;

sub _words_year {
    my ($s, $whole) = @_;
    (my $digits = $s) =~ s/\A-//;
    croak "non-canonical year in '$whole'"
        if ($s =~ /\A-/ && $digits =~ /\A0+\z/) || (length($digits) > 4 && $digits =~ /\A0/);
    croak "week_year out of range in '$whole'" if length($digits) > 9;
    return 0 + $s;
}

# Strict inverse of words(): returns the list (week_year, day). Exact casing and spacing; the
# ordinal suffix must be the right one for the number; 'Autumn' is accepted as well as 'Fall'.
sub parse_words {
    my $s = @_ > 1 ? $_[1] : $_[0];    # function or class method
    croak 'not an Earth Metric Time date in words: undef' unless defined $s;
    croak 'not an Earth Metric Time date in words' if ref $s;
    my ($y, $d);
    if ($s =~ /\A$W_YEAR day ([0-9]{3})\z/) {
        ($y, $d) = (_words_year($1, $s), 0 + $2);
    }
    elsif ($s =~ /\Athe $W_ORD $W_WD of (?:Q([1-4])|(Winter|Spring|Summer|Fall|Autumn)) $W_YEAR\z/) {
        my ($n, $suf, $wd, $q, $season, $ys) = ($1, $2, $3, $4, $5, $6);
        croak "wrong ordinal suffix in '$s'" if ordinal($n) ne "$n$suf";
        croak "a quarter has 13 weeks: '$s'" if $n > 13;
        $q = defined $q ? $q - 1 : $SEASON_INDEX{$season};
        ($y, $d) = (_words_year($ys, $s), $q * 91 + ($n - 1) * 7 + $WEEKDAY_INDEX{$wd});
    }
    elsif ($s =~ /\Athe $W_ORD $W_WD of $W_YEAR\z/) {
        my ($n, $suf, $wd, $ys) = ($1, $2, $3, $4);
        croak "wrong ordinal suffix in '$s'" if ordinal($n) ne "$n$suf";
        ($y, $d) = (_words_year($ys, $s), ($n - 1) * 7 + $WEEKDAY_INDEX{$wd});
    }
    elsif ($s =~ /\A$W_WD of week ([1-9][0-9]?), $W_YEAR\z/) {
        ($y, $d) = (_words_year($3, $s), ($2 - 1) * 7 + $WEEKDAY_INDEX{$1});
    }
    elsif ($s =~ /\Aleap $W_WD $W_YEAR\z/) {
        ($y, $d) = (_words_year($2, $s), 364 + $WEEKDAY_INDEX{$1});
    }
    elsif ($s =~ /\Amoon ([1-9][0-9]?), day ([1-9][0-9]?), $W_YEAR\z/) {
        my ($mo, $dm, $ys) = ($1, $2, $3);
        croak "a year has 13 moons of 28 days: '$s'" if $mo > 13 || $dm > 28;
        ($y, $d) = (_words_year($ys, $s), ($mo - 1) * 28 + $dm - 1);
    }
    else {
        croak "not an Earth Metric Time date in words: '$s'";
    }
    croak "no such day in that year: '$s'" if $d >= year_length($y);
    return ($y, $d);
}

# The instant at the start (00:00 UTC) of a day written in words.
sub from_words {
    my ($class, $s) = @_;
    return $class->from_fields(parse_words($s));
}

# ---------- recurrences ----------

# Day number of the nth (1..13, or -1..-13 counting from the end) given weekday (1 = Monday)
# of a quarter (1..4) of a week-year.
sub nth_weekday_of_quarter {
    shift if @_ == 5;    # class method
    my ($week_year, $quarter_number, $n, $iso_weekday) = @_;
    _check_year($week_year);
    $quarter_number = _int_arg($quarter_number, 'quarter_number');
    $n              = _int_arg($n,              'n');
    $iso_weekday    = _int_arg($iso_weekday,    'iso_weekday');
    croak 'out of range'
        if $quarter_number < 1 || $quarter_number > 4 || $iso_weekday < 1 || $iso_weekday > 7
        || $n == 0 || $n < -13 || $n > 13;
    my $week = $n > 0 ? $n - 1 : 13 + $n;
    return ($quarter_number - 1) * 91 + $week * 7 + $iso_weekday - 1;
}

# Day number of the nth (1..52 or 53, or negative from the end) given weekday of a week-year.
sub nth_weekday_of_year {
    shift if @_ == 4;    # class method
    my ($week_year, $n, $iso_weekday) = @_;
    my $weeks = year_length($week_year) / 7;
    $n           = _int_arg($n,           'n');
    $iso_weekday = _int_arg($iso_weekday, 'iso_weekday');
    croak 'out of range' if $iso_weekday < 1 || $iso_weekday > 7 || $n == 0 || $n < -$weeks || $n > $weeks;
    my $week = $n > 0 ? $n - 1 : $weeks + $n;
    return $week * 7 + $iso_weekday - 1;
}

# The start (00:00 UTC) of the next nth-weekday-of-the-quarter strictly after this instant.
sub next_quarterly {
    my ($self, $n, $iso_weekday) = @_;
    my $y = $self->week_year;
    for my $yy ($y, $y + 1) {
        for my $q (1 .. 4) {
            my $t = $self->from_fields($yy, nth_weekday_of_quarter($yy, $q, $n, $iso_weekday));
            return $t if $t > $self;
        }
    }
    croak 'unreachable';
}

1;

__END__

=encoding utf8

=head1 NAME

Time::EarthMetric - Earth Metric Time: one decimal clock and calendar for the whole Earth

=head1 VERSION

0.1 (specification 1.0 draft 7). Not yet published on CPAN.

=head1 SYNOPSIS

    use Time::EarthMetric;

    my $t = Time::EarthMetric->from_epoch(1796906937, 600_000_000);   # POSIX seconds + ns
    print $t->stamp(3), "\n";          # 2026@346.534
    print $t->time, "\n";              # 534emt
    print $t->words('display'), "\n";  # Thursday · week 50 · Q4
    print $t->words, "\n";             # the 11th Thursday of Q4 2026

    my $u = Time::EarthMetric->parse('2026@346.534');
    print $u->unix_ns, "\n";           # 1796906937600000000 (a decimal string)
    print $u->week_year, ' ', $u->day, "\n";   # 2026 346

=head1 DESCRIPTION

Earth Metric Time (EMT) writes an instant as a week-year, a day number counted from 0
and the decimal fraction of the UTC day that has elapsed: C<2026@346.534>. It is an exact
function of POSIX time; there are no time zones and no Gregorian months (optional four-week
I<moons> exist as display labels).

An object is immutable and holds the Unix day and the nanoseconds of that day as two
native 64-bit integers. No floating point is used anywhere. L<Math::BigInt> is loaded
only when a count of nanoseconds since the epoch does not fit in 64 bits (instants outside
about 1678-2262, when you ask for C<unix_ns_bigint>, C<diff_ns> across more than about 290
years, or pass such a value in), and when parsing a fraction of 12 or more digits.

B<There is no C<year> method.> The year number is the ISO 8601 week-numbering year and
differs from the Gregorian year on a few days around most New Years (1 January 2027 is
C<2026@368>), so it is always called C<week_year>. Week-years are limited to
-999 999 999 .. 999 999 999.

The day number counts from 0 (it measures days elapsed). The arithmetic fields C<week>,
C<weekday> and C<quarter> also count from 0 (weekday 0 is Monday). For display use the
1-based labels C<iso_week> (1-53), C<iso_weekday> (1 = Monday), C<quarter_number> (1-4) and
C<week_of_quarter> (1-13); the leap week (days 364-370) has no quarter number.

=head1 CONSTRUCTORS

=over 4

=item from_unix_ns($ns)

Nanoseconds since 1970-01-01T00:00:00Z as a native integer, a decimal string of any length
or a L<Math::BigInt> (not a Math::BigFloat). A floating-point number is refused.

=item from_epoch($seconds, $nanoseconds = 0), from_epoch_ms($ms)

Whole POSIX seconds plus nanoseconds (0 .. 999_999_999); milliseconds. Integers only.

=item from_unix_day($unix_day, $ns_of_day = 0), from_mjd_day($mjd_day, $ns_of_day = 0)

=item from_fields($week_year, $day, $ns_of_day = 0)

Dies if the day does not exist in that week-year.

=item parse($string)

Strict parser for the stamp (C<2026@346.534>), the restricted form (C<2026emt346.534>) and
the day count (C<mjd61384.534>, C<MJD 61384.534>). Returns the B<earliest nanosecond inside
the interval> the string names (the floor of its start when the interval is narrower than a
nanosecond and holds none), so that C<< parse($t->stamp($p))->stamp($p) >> is always the same
string and C<< parse($t->stamp(14)) == $t >>. Dies on anything else.

=item parse_url($string)

As C<parse>, also accepting C<2026%40346.534>.

=item from_words($string)

The start (00:00 UTC) of a day written in words; see L</DATES IN WORDS>.

=item now

Reads the system clock (microsecond resolution, as integers).

=back

=head1 FIELDS

All return native integers unless stated.

=over 4

=item week_year, day, ns_of_day, unix_day, mjd_day

=item week, weekday, quarter

0-based, for arithmetic. C<quarter> is 4 in the leap week.

=item iso_week, iso_weekday, quarter_number, week_of_quarter

1-based display labels. C<quarter_number> and C<week_of_quarter> are C<undef> in the leap week.

=item moon, day_of_moon

The optional four-week moons: C<moon> 1-13 and C<day_of_moon> 1-28, both C<undef> in the leap
week. Every moon begins on a Monday.

=item weekday_name

C<Monday> .. C<Sunday>.

=item leap_week, long_year

1 or 0.

=item fields

A hash reference of the nine specification fields (week_year, day, ns_of_day, weekday, week,
quarter, leap_week, long_year, mjd_day).

=item labels

A hash reference of the eight display labels (iso_week, iso_weekday, quarter_number,
week_of_quarter, weekday_name, leap_week, moon, day_of_moon). Also a function, C<labels($week_year, $day)>.

=item epoch, nanosecond

Whole POSIX seconds (floored) and the nanoseconds within that second.

=item epoch_ms

Milliseconds, floored: a native integer, or a L<Math::BigInt> beyond about 290 000 years from 1970.

=item unix_ns

Nanoseconds since the epoch as a B<decimal string> (it overflows 64 bits outside about 1678-2262).

=item unix_ns_bigint

The same as a L<Math::BigInt>.

=back

=head1 FORMATTING

Fractions are truncated, never rounded. The precision is the number of fraction digits, 0-18.

    $t->stamp($p = 5)        2026@346.53412      ($p = 0 gives the date)
    $t->date                 2026@346
    $t->restricted($p = 5)   2026emt346.53412    only where '@' is forbidden
    $t->url($p = 5)          2026%40346.53412    inside a URL path or query
    $t->short($p = 3)        @346.534            display only, never parsed
    $t->time($p = 3)         534emt, 534.12emt   $p >= 3
    $t->clock($p = 3)        .534                clock faces only
    $t->mjd($p = 5)          mjd61384.53412

Stringification (C<"$t">) gives C<stamp(5)>.

=head1 COMPARISON

C<< <=> >>, C<==>, C<!=>, C<< < >> and the other numeric operators compare instants (and die if
the other operand is not a Time::EarthMetric); C<compare($other)> returns -1, 0 or 1.
The string operators C<eq>, C<ne>, C<cmp> and C<lt> are not overloaded: they compare the
five-digit stamp strings, so C<< is($t, '2026@346.53400') >> works. C<cmp> is B<not> instant
order (it ignores digits beyond the fifth, and negative or five-digit years sort wrongly);
sort instants with C<< <=> >>.

=head1 ARITHMETIC

C<plus_ns($n)>, C<plus_days($n)>, C<plus_weeks($n)>, and
C<< plus_years($n, overflow => 'clamp' | 'error') >>, which keeps the day number; a leap-week
day landing in a short year clamps to day 363 by default. Each returns a new instant and dies
if the result lies outside the supported week-years.

C<diff_ns($other)> returns C<$self - $other> in nanoseconds: a native integer under about
290 years, otherwise a L<Math::BigInt>.

=head1 DATES IN WORDS

English only. For 2026@346:

    $t->words('day')       2026 day 346
    $t->words('quarter')   the 11th Thursday of Q4 2026     (the default)
    $t->words('season')    the 11th Thursday of Fall 2026
    $t->words('year')      the 50th Thursday of 2026
    $t->words('week')      Thursday of week 50, 2026
    $t->words('moon')      moon 13, day 11, 2026
    $t->words('display')   Thursday · week 50 · Q4          (a character string; U+00B7)

In the leap week the quarter, season and moon styles give C<leap Thursday 2026> and the display gives
C<Thursday · leap week>. Seasons are names for quarters (Q1 Winter, Q2 Spring, Q3 Summer, Q4 Fall),
not astronomical seasons; use Q1-Q4 in schedules and software.

C<words($week_year, $day, $style)> is also a function. C<parse_words($string)> returns the list
C<($week_year, $day)> and accepts exactly those forms (exact casing and spacing, the correct
ordinal suffix, C<Autumn> as well as C<Fall>); it dies on anything else. C<ordinal($n)> gives
C<1st>, C<11th>, C<22nd>.

=head1 UNITS OF DURATION

Constants in integer nanoseconds, exported on request (or all with C<:units>):

    DAY        d    86_400_000_000_000   24 h
    DECIDAY    dd    8_640_000_000_000   2 h 24 min
    CENTIDAY   cd      864_000_000_000   14 min 24 s
    MILLIDAY   md       86_400_000_000   86.4 s
    MICRODAY   ud           86_400_000   0.0864 s

C<UNITS> is the list C<(['DAY', 'd', DAY], ['DECIDAY', 'dd', DECIDAY], ...)>, largest first.
Read a clock digit by digit: C<.534> is 5 deci, 3 centi, 4 milli.

=head1 DURATIONS IN WORDS

    duration_words($ns, $unit = 'auto', $style = 'short', $p = 0)

    duration_words(1_800_000_000_000)                    2 centi       (30 minutes)
    duration_words(1_800_000_000_000, 'auto', 'formal')  2 centidays
    duration_words(43_200_000_000_000, 'd', 'short', 1)  0.5 days

The number is exactly C<format_duration>'s number (truncated toward zero). The short style uses
C<day>/C<days> and C<deci>, C<centi>, C<milli>, C<micro> with no plural; the formal style uses
C<deciday>/C<decidays> and so on. The singular is used only when the number is exactly C<1> or
C<-1>. Unit C<auto> picks the largest unit of which the duration holds one whole.

C<parse_duration_words($string)> reads both styles back strictly (lower case, one space, singular
only with 1) and returns signed nanoseconds as C<parse_duration> does.

=head1 RECURRENCES

=over 4

=item nth_weekday_of_quarter($week_year, $quarter_number, $n, $iso_weekday)

The day number of the C<$n>th (1..13, or -1..-13 counting from the end) given weekday
(1 = Monday) of a quarter (1..4). "Every third Monday of the quarter" is days 14, 105, 196, 287
in every year.

=item nth_weekday_of_year($week_year, $n, $iso_weekday)

The day number of the C<$n>th (1..52 or 53, or negative) given weekday of a week-year.

=item $t->next_quarterly($n, $iso_weekday)

The start (00:00 UTC) of the next C<$n>th-weekday-of-the-quarter strictly after C<$t>, as an instant.

=back

=head1 FUNCTIONS

Exported on request:

=over 4

=item parse_time($string)

C<534emt>, C<534.12emt>, C<534 EMT> to nanoseconds of day (a native integer).

=item format_time_of_day($ns_of_day, $p = 3)

=item format_duration($ns, $unit = 'd', $p = 3)

Units C<d>, C<dd>, C<cd>, C<md>, C<ud> (C<µd> is accepted and written C<ud>). C<$ns> is an integer, a string
of decimal digits with an optional leading C<->, or a L<Math::BigInt>. Truncated toward zero.

=item parse_duration($string)

C<0.0625d>, C<2cd>, C<1.5dd>, C<62.5md>, C<10ud>, C<-1.5d> to signed nanoseconds: the smallest magnitude inside
the written interval, so that formatting it again gives the same string. Returns a native
integer, or a L<Math::BigInt> when the result needs more than 18 digits.

=item spoken($millidays)

C<five thirty-four E M T>. Also a method, C<< $t->spoken >>.

=item year_start($week_year), year_length($week_year), is_long_year($week_year)

The Unix day of day 0, the length (364 or 371) and whether it is 371.

=item looks_like_stamp($string)

=item ordinal, labels, words, parse_words, nth_weekday_of_quarter, nth_weekday_of_year

See L</DATES IN WORDS> and L</RECURRENCES>.

=item duration_words, parse_duration_words, DAY, DECIDAY, CENTIDAY, MILLIDAY, MICRODAY, UNITS

See L</DURATIONS IN WORDS> and L</UNITS OF DURATION>.

=back

=head1 A STAMP IS NOT AN E-MAIL ADDRESS

C<2026@346.534> has the shape of C<user@host>. Never pass a stamp to an e-mail validator, a
linkifier or a tool taking C<user@host>; C<looks_like_stamp> lets you test for one first.
L<Email::Valid> B<accepts> C<2026@346.534>, C<2026@046.534> and C<2026@100.5> with its
default settings and rejects them only with C<< -tldcheck => 1 >>. Inside a URL use
C<< $t->url >> (it writes C<%40>); where C<@> is forbidden use C<< $t->restricted >>.

=head1 SEE ALSO

L<Time::EarthMetric::DateTime>, L<Time::EarthMetric::TimePiece>, L<https://earthmetrictime.org>

=head1 BUGS AND REPOSITORY

Source: L<https://github.com/wrodenbusch/metric-time> (directory F<libs/perl>).
Report bugs at L<https://github.com/wrodenbusch/metric-time/issues>.

=head1 AUTHOR

Earth Metric Time contributors

=head1 COPYRIGHT AND LICENSE

Copyright 2026 Earth Metric Time contributors.

Licensed under either of the MIT licence or the Apache License 2.0, at your option. The texts
are in the files F<LICENSE-MIT> and F<LICENSE-APACHE> of this distribution.

=cut
