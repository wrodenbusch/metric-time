package Time::EarthMetric;

use 5.010;
use strict;
use warnings;
use Carp qw(croak);
use Exporter qw(import);

our $VERSION = '0.1.0';

our @EXPORT_OK = qw(
    parse_time format_time_of_day format_duration parse_duration spoken
    year_start year_length is_long_year
    looks_like_stamp
);

use constant {
    NS_PER_DAY          => 86_400_000_000_000,
    MJD_UNIX_EPOCH      => 40_587,
    MAX_FRACTION_DIGITS => 18,
    _UNIX_DAY           => 0,
    _NS_OF_DAY          => 1,
    _WEEK_YEAR          => 2,
    _DAY                => 3,
    # Week-years are limited to nine digits so that every intermediate value stays
    # far inside a signed 64-bit integer.
    _MAX_YEAR           => 999_999_999,
    _MAX_UNIX_DAY       => 365_250_000_000,
};

use overload
    '""'  => sub { $_[0]->stamp },
    '<=>' => sub { my ($a, $b, $swap) = @_; my $r = _cmp($a, $b); $swap ? -$r : $r },
    'cmp' => sub { my ($a, $b, $swap) = @_; my $r = _cmp($a, $b); $swap ? -$r : $r },
    '==' => sub { _cmp($_[0], $_[1]) == 0 },
    'eq' => sub { _cmp($_[0], $_[1]) == 0 },
    '!=' => sub { _cmp($_[0], $_[1]) != 0 },
    'ne' => sub { _cmp($_[0], $_[1]) != 0 },
    'bool' => sub { 1 };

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
    croak 'instant out of range' if $unix_day > _MAX_UNIX_DAY || $unix_day < -_MAX_UNIX_DAY();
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
    croak 'instant out of range' if abs($seconds) > 86_400 * _MAX_UNIX_DAY;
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
    $self->[_DAY]       = $unix_day - year_start($wy);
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

sub plus_weeks { return $_[0]->plus_days(7 * _int_arg($_[1], 'weeks')) }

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

my %UNIT_DIGITS = ('d' => 0, 'md' => 3, 'ud' => 6, "\x{b5}d" => 6, "\xc2\xb5d" => 6);

# Decimal days ('0.062d'), millidays ('62.500md') or microdays ('ud'), truncated toward zero.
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
        require Math::BigInt;
        my $big = ref $ns ? $ns->copy : Math::BigInt->new($ns // 'x');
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

# '0.0625d', '62.5md', '10ud', '-1.5d' -> signed nanoseconds. The same rule as for instants,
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
        unless !ref $s && $s =~ /\A(-?)([0-9]+)(?:\.([0-9]{1,18}))?(d|md|ud|\x{b5}d|\xc2\xb5d)\z/;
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

1;

__END__

=encoding utf8

=head1 NAME

Time::EarthMetric - Earth Metric Time: one decimal clock and calendar for the whole Earth

=head1 SYNOPSIS

    use Time::EarthMetric;

    my $t = Time::EarthMetric->from_epoch(1796906937);   # whole POSIX seconds
    print $t->stamp(3), "\n";      # 2026@346.534
    print $t->time, "\n";          # 534emt
    print $t->week_year, ' ', $t->day, ' ', $t->weekday, "\n";   # 2026 346 3

    my $u = Time::EarthMetric->parse('2026@346.534');
    print $u->unix_ns, "\n";       # 1796906937600000000 (a decimal string)

=head1 DESCRIPTION

Earth Metric Time (EMT) writes an instant as a week-year, a day number counted from 0
and the decimal fraction of the UTC day that has elapsed: C<2026@346.534>. It is an exact
function of POSIX time; there are no time zones and no months.

An object is immutable and holds the Unix day and the nanoseconds of that day as two
native 64-bit integers. No floating point is used anywhere. L<Math::BigInt> is loaded
only when a count of nanoseconds since the epoch does not fit in 64 bits (instants outside
about 1678-2262, when you ask for C<unix_ns_bigint>, C<diff_ns> across more than about 290
years, or pass such a value in), and when parsing a fraction of 12 or more digits.

B<There is no C<year> method.> The year number is the ISO 8601 week-numbering year and
differs from the Gregorian year on a few days around most New Years (1 January 2027 is
C<2026@368>), so it is always called C<week_year>. Days, weeks, weekdays and quarters count
from 0; weekday 0 is Monday.

=head1 CONSTRUCTORS

=over 4

=item from_unix_ns($ns)

Nanoseconds since 1970-01-01T00:00:00Z as a native integer, a decimal string of any length
or a L<Math::BigInt>. A floating-point number is refused.

=item from_epoch($seconds, $nanoseconds = 0), from_epoch_ms($ms)

=item from_unix_day($unix_day, $ns_of_day = 0), from_mjd_day($mjd_day, $ns_of_day = 0)

=item from_fields($week_year, $day, $ns_of_day = 0)

Dies if the day does not exist in that week-year.

=item parse($string)

Strict parser for the stamp (C<2026@346.534>), the restricted form (C<2026emt346.534>) and
the day count (C<mjd61384.534>, C<MJD 61384.534>). Returns the B<earliest nanosecond inside the interval> the string names (the floor of its
start when the interval is narrower than a nanosecond and holds none), so that
C<< parse($t->stamp($p))->stamp($p) >> is always the same string and C<< parse($t->stamp(14)) == $t >>. Dies on anything else.

=item parse_url($string)

As C<parse>, also accepting C<2026%40346.534>.

=item now

Reads the system clock (microsecond resolution, as integers).

=back

=head1 FIELDS

C<week_year>, C<day>, C<ns_of_day>, C<weekday>, C<week>, C<quarter> (4 means the leap week),
C<leap_week>, C<long_year>, C<mjd_day>, C<unix_day>, C<iso_week>, C<iso_weekday>, C<fields>
(a hash reference of the nine specification fields), C<epoch> (whole seconds, floored),
C<nanosecond>, C<epoch_ms> (a Math::BigInt when beyond 64 bits), C<unix_ns> (decimal string), C<unix_ns_bigint>.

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

Stringification (C<"$t">) gives C<stamp(5)>. C<< <=> >>, C<==>, C<eq> and friends compare instants.

=head1 ARITHMETIC

C<plus_ns($n)>, C<plus_days($n)>, C<plus_weeks($n)>, C<diff_ns($other)>, and
C<< plus_years($n, overflow => 'clamp' | 'error') >>, which keeps the day number; a leap-week
day landing in a short year clamps to day 363 by default.

=head1 FUNCTIONS

Exported on request: C<parse_time($string)> (C<534emt>, C<534.12emt>, C<534 EMT> to nanoseconds
of day), C<format_time_of_day($ns_of_day, $p = 3)>, C<format_duration($ns, $unit = 'd', $p = 3)>
with units C<d>, C<md>, C<ud>; C<parse_duration($string)> (C<0.0625d>, C<62.5md>, C<10ud>, C<-1.5d> to signed
nanoseconds: the smallest magnitude inside the written interval, so that formatting it again gives
the same string; a L<Math::BigInt> when the result needs more than 18 digits); C<spoken($millidays)>,
also a method C<< $t->spoken >> (C<five thirty-four E M T>); C<year_start($week_year)> (a Unix day), C<year_length($week_year)>,
C<is_long_year($week_year)>, C<looks_like_stamp($string)>.

=head1 A STAMP IS NOT AN E-MAIL ADDRESS

C<2026@346.534> has the shape of C<user@host>. Never pass a stamp to an e-mail validator, a
linkifier or a tool taking C<user@host>; C<looks_like_stamp> lets you test for one first.
See F<STATUS.md> for what L<Email::Valid> does with stamps.

=head1 SEE ALSO

L<Time::EarthMetric::DateTime>, L<Time::EarthMetric::TimePiece>, L<https://earthmetrictime.com>

=head1 AUTHOR

Earth Metric Time contributors

=cut
