#!/bin/sh
# SimpleTune: checks the code without the game, in a few seconds. Run it before every commit.
# Needs luajit and luacheck (Debian/Ubuntu: apt-get install luajit lua-check).
# Developer tool, never packed.
cd "$(dirname "$0")/.." || exit 1
failed=0
fail() { echo "$1"; failed=1; }

files=$(git ls-files -co --exclude-standard '*.lua')
for file in $files; do
  luajit -bl "$file" > /dev/null || fail "SYNTAX $file"
done

# 113: the game's own globals. 631: long lines.
luacheck $files --std luajit --globals electrics --ignore 113 631 -q --no-color | grep -v '^$' | grep -v '^Total: 0 ' && failed=1

# Everything in the mod is in English (the degree sign is the only other character in use).
grep -nP '[^\x00-\x7F°]' $files && fail "Characters that don't belong in English text, see above"

version=$(sed -n 's/^local version = "\(.*\)"$/\1/p' lua/ge/extensions/simpleTune.lua)
grep -q "Version $version " README.md || fail "README.md does not name version $version"

[ $failed = 0 ] && echo "All good: $(echo "$files" | wc -l) Lua files, version $version"
exit $failed
