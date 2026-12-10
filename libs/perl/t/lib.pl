use strict;
use warnings;
use File::Basename qw(dirname);
use File::Spec;
use JSON::PP ();

# The shared test suite: vectors/vectors.json at the repository root (or $EMT_VECTORS).
sub load_vectors {
    my $path = $ENV{EMT_VECTORS}
        // File::Spec->catfile(dirname(__FILE__), (File::Spec->updir) x 3, 'vectors', 'vectors.json');
    open my $fh, '<:raw', $path or die "cannot open the vectors at $path: $!";
    local $/;
    my $v = JSON::PP->new->utf8->decode(<$fh>);
    close $fh;
    return $v;
}

1;
