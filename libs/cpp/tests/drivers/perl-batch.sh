#!/bin/sh
# Perl library (libs/perl) with the build machine's perl (core modules only).
exec perl "$(dirname "$0")/perl-batch.pl"
