#!/usr/bin/env perl
use strict;
use warnings;
use Test::More;
use Path::Tiny qw( tempdir );
use IPC::Open3 qw( open3 );
use Symbol qw( gensym );

# bin/mcp-wiki refuses to start on a wiki_root that is no directory, so a host
# that starts it unattended sees a failed server, not a healthy one whose every
# call answers "Invalid wiki_root".

sub run_cli {
    my (@args) = @_;
    my $err = gensym;
    my $pid = open3( my $in, my $out, $err, $^X, '-Ilib', 'bin/mcp-wiki', @args );
    close $in;    # EOF on stdin ends a server that did start
    my $stdout = do { local $/; <$out> };
    my $stderr = do { local $/; <$err> };
    waitpid $pid, 0;
    return ( $? >> 8, $stdout // '', $stderr // '' );
}

my $dir = tempdir;

for my $case (
    [ 'a missing directory', "$dir/nope" ],
    [ 'a file',              do { my $f = $dir->child('file.md'); $f->spew('x'); "$f" } ],
) {
    my ( $label, $root ) = @$case;
    my ( $code, undef, $stderr ) = run_cli( '--wiki-root', $root );
    isnt( $code, 0, "$label: exit status is not 0" );
    like( $stderr, qr/wiki.root.*\Q$root\E/i, "$label: the message names the wiki root" );
    unlike( $stderr, qr/ at \S+ line \d+/, "$label: and carries no Perl file and line" );
}

my ( $code, undef, $stderr ) = run_cli( '--wiki-root', "$dir" );
is( $code, 0, 'a directory starts and ends cleanly on EOF' );
is( $stderr, '', 'without a message' );

done_testing;
