#!/bin/bash
set -eu
cd "$(dirname "$0")"
base=$(mktemp -d)
trap 'rm -rf "$base"' EXIT
for side in A B; do
  app="$base/$side sample.app"
  mkdir -p "$app/Contents/MacOS"
  cat > "$app/Contents/Info.plist" <<PLIST
<plist version="1.0"><dict>
<key>CFBundleExecutable</key><string>sample</string>
<key>CFBundleIdentifier</key><string>local.delta.fixture.$$</string>
</dict></plist>
PLIST
  cat > "$app/Contents/MacOS/sample" <<'PERL'
#!/usr/bin/perl
my $child = fork();
die unless defined $child;
if (!$child) {
  my $buffer = 'x' x (($0 =~ /B sample/ ? 32 : 4)*1024*1024);
  sleep 15;
  exit;
}
$SIG{TERM} = sub { kill 'TERM', $child; waitpid($child,0); exit; };
waitpid($child,0);
PERL
  chmod +x "$app/Contents/MacOS/sample"
done
a="$base/A sample.app"
b="$base/B sample.app"
dd if=/dev/zero of="$b/padding" bs=1024 count=1024 2>/dev/null
./desktop-delta "$a" "$b" 3 0.1 1 > "$base/result"
cat "$base/result"
/usr/bin/perl -MJSON::PP -ne '
  $r=decode_json($_);
  if ($r->{type} eq "sample") {
    die unless @{$r->{tree}{pids}} == 2;
    for (@{$r->{tree}{pids}}) {die "survivor $_" if kill 0,$_}
    $counts{$r->{side}}++;
  }
  if ($r->{type} eq "summary") {
    die unless $r->{delta}{package_kib} == 1024 && $r->{delta}{median_rss_kib} > 16384;
    $ok++;
  }
  END {die unless $ok == 1 && $counts{A} == 3 && $counts{B} == 3}
' "$base/result"
"$b/Contents/MacOS/sample" & existing=$!
trap 'kill "$existing" 2>/dev/null || true; rm -rf "$base"' EXIT
sleep 0.3
if ./desktop-delta "$a" "$b" 1 1 0.1 > "$base/refused" 2> "$base/error"; then exit 1; fi
grep 'Already running' "$base/error"
test ! -s "$base/refused"
kill -0 "$existing"
printf '#!/bin/sh\nexit 0\n' > "$a/Contents/MacOS/sample"
if ./desktop-delta "$a" "$a" 1 1 0.3 > "$base/early" 2> "$base/error"; then exit 1; fi
grep -E 'Root missing|Application exited' "$base/error"
! grep -q summary "$base/early" || exit 1
