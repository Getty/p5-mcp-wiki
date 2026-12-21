#!/usr/bin/env perl
use strict;
use warnings;
use Test::More;
use Path::Tiny qw( tempdir );

# A wiki_root given as ~/... is served from the expanded path, and git is
# found from the same path: history and commits must not silently turn off.
# Opt-in against the real Git::Raw, hermetic like t/42.
my $home;
BEGIN {
    $home = tempdir;
    $ENV{HOME}                = "$home";
    $ENV{XDG_CONFIG_HOME}     = "$home";
    $ENV{GIT_CONFIG_NOSYSTEM} = 1;
    delete @ENV{qw( GIT_AUTHOR_NAME GIT_AUTHOR_EMAIL GIT_COMMITTER_NAME GIT_COMMITTER_EMAIL GIT_DIR )};
}

# MCP::Server must be loaded before Git::Raw (see t/42)
use MCP::Wiki::Server;

BEGIN {
    plan skip_all => 'Git::Raw not installed (opt-in test against the real API)'
        unless eval { require Git::Raw; 1 };
}

my $wiki = $home->child('wiki');
$wiki->mkpath;
Git::Raw::Repository->init( "$wiki", 0 );

my @warnings;
local $SIG{__WARN__} = sub { push @warnings, @_ };
my $server = MCP::Wiki::Server->new( wiki_root => '~/wiki', use_git => 1 );

is_deeply( \@warnings, [], 'no warning: the repository is found from ~/wiki' );
ok( $server->git_history, 'there is a history' );

sub call {
    my ( $name, $args ) = @_;
    my ($tool) = grep { $_->name eq $name } @{ $server->server->tools };
    return $tool->code->( $tool, $args );
}

my $res = call( create_page => { page => 'a.md', content => "# A\ntext\n" } );
ok( !$res->{isError}, 'create_page succeeds' );
$res = call( update_paragraph => { page => 'a.md', heading_path => 'A', content => "more\n" } );
ok( !$res->{isError}, 'update_paragraph succeeds' );
$res = call( get_section_history => { page => 'a.md', heading_path => 'A' } );
ok( !$res->{isError}, 'get_section_history answers' )
    or diag $res->{content}[0]{text};
is( $res->{structuredContent}{count}, 2, 'both writes are in the history' );

done_testing;
