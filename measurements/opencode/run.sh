#!/bin/bash
# From the repository root, pass the two verified, mounted .app paths.
set -euo pipefail
[[ $# == 2 && -x ./desktop-delta ]]
for app in "$@"; do
  /usr/bin/codesign --verify --deep --strict "$app"
  /usr/sbin/spctl --assess --type execute --verbose=2 "$app"
done
root=$(mktemp -d)
echo "Temporary profiles and diagnostics in $root" >&2
for side in A B; do
  mkdir -p "$root/$side"/{tmp,config,cache,data,state,work}
done
cat > "$root/launch.js" <<'JS'
    const env = $.NSProcessInfo.processInfo.environment
    const base = ObjC.unwrap(env.objectForKey('EXPERIMENT'))
    const home = base+'/'+app.side
    task.launchPath = app.exe
    if (app.side === "A") task.arguments = ["--user-data-dir="+home+"/electron"]
    task.currentDirectoryPath = home+'/work'
    task.environment = {HOME:home, CFFIXED_USER_HOME:home, TMPDIR:home+'/tmp/',
        XDG_CONFIG_HOME:home+'/config', XDG_CACHE_HOME:home+'/cache',
        XDG_DATA_HOME:home+'/data', XDG_STATE_HOME:home+'/state',
        OPENCODE_TEST_HOME:home, OPENCODE_DISABLE_AUTOUPDATE:'true', PATH:'/usr/bin:/bin:/usr/sbin:/sbin', LANG:'en_US.UTF-8'}
    task.standardInput = $.NSFileHandle.fileHandleWithNullDevice
    task.standardOutput = task.standardError = $.NSFileHandle.fileHandleForWritingAtPath(home+'/log')
JS
touch "$root/A/log" "$root/B/log"
# Substitute only the launch environment in a private copy of desktop-delta.
sed -e "/^    task.launchPath = app.exe$/r $root/launch.js" \
    -e '/^    task.launchPath = app.exe$/d' -e '/^    task.standardInput =/d' desktop-delta > "$root/measure.js"
EXPERIMENT="$root" /usr/bin/osascript -l JavaScript "$root/measure.js" "$1" "$2" 5 0.5 3
