use 5.010;
use strict;
use warnings;
use ExtUtils::MakeMaker;

WriteMakefile(
    NAME             => 'Time::EarthMetric',
    VERSION_FROM     => 'lib/Time/EarthMetric.pm',
    ABSTRACT         => 'Earth Metric Time: one decimal clock and calendar for the whole Earth',
    AUTHOR           => 'Earth Metric Time contributors',
    LICENSE          => 'mit',           # also Apache-2.0, at the user's choice; see LICENSE-MIT and LICENSE-APACHE
    MIN_PERL_VERSION => '5.010',
    PREREQ_PM        => {
        'Carp'         => 0,
        'Exporter'     => 0,
        'Math::BigInt' => '1.999717',
        'Time::HiRes'  => 0,
        'Time::Piece'  => 0,
    },
    TEST_REQUIRES => {
        'Test::More' => '0.98',
        'JSON::PP'   => 0,
    },
    META_MERGE => {
        'meta-spec' => { version => 2 },
        resources   => { homepage => 'https://earthmetrictime.com' },
        prereqs     => {
            runtime => {
                recommends => { 'DateTime' => 0 },    # only for Time::EarthMetric::DateTime
            },
        },
    },
    test => { TESTS => 't/*.t' },
);
