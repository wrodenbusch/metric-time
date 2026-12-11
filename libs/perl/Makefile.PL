use 5.010;
use strict;
use warnings;
use ExtUtils::MakeMaker;

WriteMakefile(
    NAME             => 'Time::EarthMetric',
    VERSION_FROM     => 'lib/Time/EarthMetric.pm',
    ABSTRACT         => 'Earth Metric Time: one decimal clock and calendar for the whole Earth',
    AUTHOR           => 'Earth Metric Time contributors',
    # MIT OR Apache-2.0, at the user's option. EUMM merges LICENSE into META_MERGE's list, so
    # META.json gets "license": ["mit", "apache_2_0"] (META.yml, spec 1.4, says open_source).
    LICENSE          => 'mit',
    MIN_PERL_VERSION => '5.010',
    CONFIGURE_REQUIRES => { 'ExtUtils::MakeMaker' => '6.64' },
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
        license     => ['apache_2_0'],
        resources   => {
            homepage   => 'https://earthmetrictime.org',
            repository => {
                type => 'git',
                url  => 'https://github.com/wrodenbusch/metric-time.git',
                web  => 'https://github.com/wrodenbusch/metric-time/tree/main/libs/perl',
            },
            bugtracker => { web => 'https://github.com/wrodenbusch/metric-time/issues' },
            license    => ['https://opensource.org/licenses/MIT', 'https://www.apache.org/licenses/LICENSE-2.0'],
        },
        prereqs     => {
            runtime => {
                recommends => { 'DateTime' => 0 },    # only for Time::EarthMetric::DateTime
            },
        },
    },
    test => { TESTS => 't/*.t' },
);
