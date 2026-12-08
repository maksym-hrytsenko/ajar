#!/bin/sh
# Runs as root. Usage: install-helper.sh <helper binary> <daemon plist> <client code requirement>
set -eu
export PATH=/usr/bin:/bin:/usr/sbin:/sbin
umask 022

label=com.maksymhrytsenko.ajar.helper
binary=/Library/PrivilegedHelperTools/$label
plist=/Library/LaunchDaemons/$label.plist
support="/Library/Application Support/Ajar"

launchctl bootout "system/$label" 2>/dev/null || true

install -d -o root -g wheel -m 755 /Library/PrivilegedHelperTools "$support"
install -o root -g wheel -m 755 "$1" "$binary"
install -o root -g wheel -m 644 "$2" "$plist"
xattr -c "$binary" "$plist"
printf '%s\n' "$3" > "$support/client-requirement"
chown root:wheel "$support/client-requirement"
chmod 644 "$support/client-requirement"

launchctl enable "system/$label"
# bootout is asynchronous, so the first attempts may fail.
attempt=0
until launchctl bootstrap system "$plist"; do
    attempt=$((attempt + 1))
    [ "$attempt" -lt 10 ] || exit 1
    sleep 0.5
done
