#!/usr/bin/env bash
set -uo pipefail
cd "${1:-$(dirname "$0")/..}" || exit 2
[ -d flutter/lib ] || { echo "::error::No flutter/lib in $PWD."; exit 2; }
status=0
# Reads whole files, so a number on the line after the bracket counts too.
no() {
  local why="$1" pattern="$2" hits
  shift 2
  hits=$(git ls-files -z -- "$@" | PATTERN="$pattern" xargs -0 perl -0777 -CSD -ne '
    BEGIN { $re = qr/$ENV{PATTERN}/ }
    next if /\x00/;
    while (/$re/g) {
      my ($at, $hit) = ($-[0], $&);
      my $line = 1 + (substr($_, 0, $at) =~ tr/\n//);
      my $start = rindex($_, "\n", $at) + 1;
      next if $ENV{PATTERN} !~ /2014/ and substr($_, $start, $at - $start) =~ m{//};
      print "$ARGV:$line: $hit\n";
    }') || { echo "::error::The search failed for: $pattern"; exit 2; }
  [ -z "$hits" ] || { echo "$hits"; echo "::error::$why"; status=1; }
}
app=('flutter/lib/*.dart' ':!flutter/lib/ui/theme.dart')
no 'A corner radius is a number: use Radii (flutter/lib/ui/theme.dart).' 'Radius\.(circular|elliptical)\(\s*[0-9]' "${app[@]}"
no 'A text size is a number: use the type styles (flutter/lib/ui/theme.dart).' '\bfontSize:\s*[0-9]' "${app[@]}"
no 'A Material color: use the palette (flutter/lib/ui/theme.dart).' '\bColors\.(?!transparent\b)[a-z]\w*' "${app[@]}"
no 'An em dash: rewrite the sentence.' '\x{2014}' '*.dart' '*.kt' '*.kts' '*.swift' '*.xml' '*.sh' '*.yml' README.md
# A curve picked again while its motion turns back makes it jump.
no 'A CurvedAnimation: use Eased (flutter/lib/ui/components/eased.dart), which keeps its curve when turned back.' '\bCurvedAnimation\(' \
  'flutter/lib/*.dart' ':!flutter/lib/ui/components/eased.dart' ':!flutter/lib/ui/components/fields.dart'
exit "$status"
