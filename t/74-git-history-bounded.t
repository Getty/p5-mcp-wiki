#!/usr/bin/env perl
use strict;
use warnings;
use Test::More;
use Path::Tiny qw( tempdir );

# get_section_history does not parse the page of every commit: where the
# page's blob equals the first parent's, the commit cannot have changed the
# section and is skipped without a parse. An optional limit stops the walk
# after that many commits. Opt-in against the real Git::Raw, hermetic like t/42.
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

my $dir = tempdir;
Git::Raw::Repository->init( "$dir", 0 );
my $server = MCP::Wiki::Server->new( wiki_root => "$dir", use_git => 1 );

sub call {
    my ( $name, $args ) = @_;
    my ($tool) = grep { $_->name eq $name } @{ $server->server->tools };
    BAIL_OUT("no tool $name") unless $tool;
    return $tool->code->( $tool, $args );
}

sub step {
    my ( $name, $args ) = @_;
    my $res = call( $name, $args );
    ok( !$res->{isError}, "$name succeeds" ) or diag $res->{content}[0]{text};
}

# page.md changes in three commits, 20 commits touch only other.md
step( create_page => { page => 'page.md',  content => "# Intro\nv1\n" } );
step( create_page => { page => 'other.md', content => "# Other\n0\n" } );
step( update_paragraph => { page => 'other.md', heading_path => 'Other', content => $_ } ) for 1 .. 20;
step( update_paragraph => { page => 'page.md', heading_path => 'Intro', content => 'v2' } );
step( update_paragraph => { page => 'other.md', heading_path => 'Other', content => $_ } ) for 21 .. 25;
step( update_paragraph => { page => 'page.md', heading_path => 'Intro', content => 'v3' } );

my $reads = 0;
{
    no warnings 'redefine';
    my $orig = \&MCP::Wiki::Git::History::_page_text_at;
    *MCP::Wiki::Git::History::_page_text_at = sub { $reads++; goto &$orig };
}

my $res = call( get_section_history => { page => 'page.md', heading_path => 'Intro' } );
ok( !$res->{isError}, 'get_section_history answers' );
is( $res->{structuredContent}{count}, 3, 'the three commits that changed the section' );
cmp_ok( $reads, '<=', 6, 'the page is read only where its blob changed (not once per commit)' )
    or diag "reads: $reads";

$reads = 0;
$res = call( get_section_history => { page => 'page.md', heading_path => 'Intro', limit => 2 } );
ok( !$res->{isError}, 'with limit it answers' );
my @all = @{ call( get_section_history => { page => 'page.md', heading_path => 'Intro' } )->{structuredContent}{commits} };
is( $res->{structuredContent}{count}, 2, 'limit 2 gives two commits' );
is_deeply( [ map { $_->{hash} } @{ $res->{structuredContent}{commits} } ],
    [ map { $_->{hash} } @all[ 0, 1 ] ], 'the newest ones' );

$res = call( get_section_history => { page => 'page.md', heading_path => 'Intro', limit => 10 } );
is( $res->{structuredContent}{count}, 3, 'a limit above the number of commits changes nothing' );

for my $bad ( 0, -1, 'x', 1.5 ) {
    $res = call( get_section_history => { page => 'page.md', heading_path => 'Intro', limit => $bad } );
    ok( $res->{isError}, "limit $bad is refused" );
    like( $res->{content}[0]{text}, qr/limit/i, 'and the message names limit' );
}

my ($tool) = grep { $_->name eq 'get_section_history' } @{ $server->server->tools };
my $limit = $tool->input_schema->{properties}{limit};
is( $limit->{type}, 'integer', 'schema: limit is an integer' );
is( $limit->{minimum}, 1, 'schema: minimum 1' );
ok( length( $limit->{description} // '' ), 'schema: limit is described' );
ok( !grep( { $_ eq 'limit' } @{ $tool->input_schema->{required} } ), 'schema: limit is optional' );

done_testing;
