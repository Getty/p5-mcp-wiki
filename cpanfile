requires 'perl', '5.020';
requires 'MCP', '0.08';          # 0.08 added tool annotations
requires 'Mojolicious';          # Required by MCP::Server
requires 'Moo';
requires 'namespace::clean';
requires 'Path::Tiny';

# Optional: history/restore tools degrade cleanly without it
recommends 'Git::Raw';

on test => sub {
  requires 'File::Find::Rule';
  requires 'JSON::MaybeXS';
  requires 'Test::More';
};

# MCP loads JSON::Schema::Tiny, which loads strictures when AUTHOR_TESTING is
# set - and dzil test sets it.
on develop => sub {
  requires 'Dist::Zilla';
  requires 'strictures', '2';
};
