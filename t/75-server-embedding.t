#!/usr/bin/env perl
use strict;
use warnings;
use Test::More;
use Path::Tiny qw( tempdir );
use MCP::Wiki::Server;

# MCP::Wiki::Server is embedded by hosts (mcp-hub mounts it in-process and in
# forked workers): ->server returns the MCP::Server with all tools, and
# new() is cheap and free of side effects, since a host builds it once to list
# the tools and once more in every worker.

my $dir = tempdir;

my @warnings;
my $server = do {
    local $SIG{__WARN__} = sub { push @warnings, @_ };
    no warnings 'redefine';
    local *IO::Socket::INET::new = sub { die "network used in the constructor\n" };
    MCP::Wiki::Server->new( wiki_root => "$dir" );
};

is_deeply( \@warnings, [], 'new() warns about nothing' );
is_deeply( [ $dir->children ], [], 'new() writes nothing into the wiki root' );
ok( !$INC{'Git/Raw.pm'} && !$INC{'MCP/Wiki/Git/History.pm'}, 'new() does not touch git' );

my $mcp = $server->server;
isa_ok( $mcp, 'MCP::Server', '->server' );
is( $mcp->name, 'MCP-Wiki', 'named MCP-Wiki' );
is( $server->server, $mcp, 'the same object on every call' );
my %tools = map { $_->name => 1 } @{ $mcp->tools };
is( scalar keys %tools, 15, 'all 15 tools are registered on it' );
ok( $tools{get_section_history} && $tools{create_page}, 'among them the history and the write tools' );

# An MCP::Server passed in gets the tools added to it
{
    my $own = MCP::Server->new( name => 'host', version => '1' );
    my $s = MCP::Wiki::Server->new( wiki_root => "$dir", server => $own );
    is( $s->server, $own, 'a passed MCP::Server is the one used' );
    is( scalar @{ $own->tools }, 15, 'and gets the tools' );
}

# A wiki_root that does not exist yet does not fail the constructor: the
# check belongs to bin/mcp-wiki and to the tool calls
{
    my $s = eval { MCP::Wiki::Server->new( wiki_root => "$dir/not-yet" ) };
    ok( $s, 'new() with a missing wiki_root does not die' ) or diag $@;
    ok( !$dir->child('not-yet')->exists, 'and does not create it' );
}

done_testing;
