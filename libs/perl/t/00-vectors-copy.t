use strict;
use warnings;
use Test::More;
use File::Basename qw(dirname);
use File::Spec;
require(File::Spec->rel2abs('lib.pl', dirname(__FILE__)));

# The distribution ships a copy of the shared vectors so that its tests run outside the
# repository. Inside the repository the copy must be byte-identical to vectors/vectors.json.
my $shipped = File::Spec->catfile(dirname(__FILE__), 'data', 'vectors.json');
ok(-e $shipped, 't/data/vectors.json is present');

my $repo = repository_vectors_path();
SKIP: {
    skip 'not inside the repository (the copy cannot be compared)', 1 unless -e $repo;
    my $slurp = sub { open my $fh, '<:raw', $_[0] or die "$_[0]: $!"; local $/; <$fh> };
    ok($slurp->($shipped) eq $slurp->($repo), 't/data/vectors.json is byte-identical to vectors/vectors.json')
        or diag('refresh it: cp ../../vectors/vectors.json t/data/vectors.json');
}

done_testing;
