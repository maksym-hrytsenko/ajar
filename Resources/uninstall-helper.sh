#!/bin/sh
# Runs as root. Removes the helper and restores normal sleep.
export PATH=/usr/bin:/bin:/usr/sbin:/sbin

label=com.maksymhrytsenko.ajar.helper
launchctl bootout "system/$label" 2>/dev/null
rm -f "/Library/LaunchDaemons/$label.plist" "/Library/PrivilegedHelperTools/$label"
rm -rf "/Library/Application Support/Ajar"
pmset -a disablesleep 0
