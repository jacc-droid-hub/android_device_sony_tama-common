#!/vendor/bin/sh
# Restore the modem profile selection after a data wipe. persist.vendor.somc.sim0 lives in /data,
# so a wipe drops it and the modem switcher loads the generic profile, then asks for a restart once
# the SIM is read. init keeps a copy on the persist partition (init.qcom.rc); put it back if the
# property is empty. A different SIM still gets its own profile (and the restart prompt).

backup=/mnt/vendor/persist/modem_profile/sim0

if [ -z "$(getprop persist.vendor.somc.sim0)" ] && [ -s "$backup" ]; then
    id=$(cat "$backup")
    case "$id" in
        *[!A-Za-z0-9._-]*|"") ;;
        *) setprop persist.vendor.somc.sim0 "$id" ;;
    esac
fi
