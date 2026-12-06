#!/usr/bin/env perl
use strict;
use warnings;
use Test::More;
use File::Spec;

# A Windows account without the symlink privilege has symlink() but gets EPERM
# at the first real link. The three tests that build symlinked fixtures decide
# by creating a real link, so they must skip their symlink parts there and run
# the rest. Linux cannot refuse a link, so each file is run in a child perl
# whose symlink() fails the way Windows does, and its TAP is judged here.

my $lib    = File::Spec->rel2abs('lib');
my $refuse = 'BEGIN { *CORE::GLOBAL::symlink = sub { $! = 1; return 0 } } '
    . 'my $f = shift; do File::Spec->rel2abs($f) or die $@ || $!; 1';

sub run_refused {
    my ($file) = @_;
    open my $fh, '-|', $^X, "-I$lib", '-MFile::Spec', '-e', $refuse, $file
        or die "cannot run $^X: $!";
    my $tap = do { local $/; <$fh> };
    close $fh;
    return ( $? >> 8, $tap );
}

for my $file ( 't/36-server-path-security.t', 't/58-server-symlink-rename-delete.t',
    't/61-server-bounded-output.t' )
{
    subtest $file => sub {
        my ( $exit, $tap ) = run_refused($file);
        is( $exit, 0, 'exits cleanly when links are refused' );
        unlike( $tap, qr/^\s*not ok/m, 'no failing test' );
        unlike( $tap, qr/symlink:|Operation not permitted/, 'no die at link creation' );
        like( $tap, qr/^\s*(?:ok \d+ .*# skip|1\.\.0 # SKIP)/mi,
            'the symlink parts are skipped with a reason' )
            or diag($tap);
        if ( $file =~ /58/ ) {
            like( $tap, qr/^1\.\.0 # SKIP .*symlink/m, 'all of it needs links: skip_all with a reason' );
        }
        else {
            like( $tap, qr/^\s*ok \d+ - /m, 'everything that needs no link still runs' );
        }
    };
}

done_testing;
