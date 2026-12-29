#!/bin/bash
#
# Copyright (C) 2018-2019 The LineageOS Project
#
# SPDX-License-Identifier: Apache-2.0
#

set -e

# Load extract_utils and do some sanity checks
MY_DIR="${BASH_SOURCE%/*}"
if [[ ! -d "${MY_DIR}" ]]; then MY_DIR="${PWD}"; fi

LINEAGE_ROOT="${MY_DIR}"/../../..

HELPER="${LINEAGE_ROOT}/vendor/lineage/build/tools/extract_utils.sh"
if [ ! -f "${HELPER}" ]; then
    echo "Unable to find helper script at ${HELPER}"
    exit 1
fi
source "${HELPER}"

# Bytes of the file at an offset, as lowercase hex
function hex_at() {
    od -An -tx1 -v -j "$(( $2 ))" -N "$(( ${#3} / 2 ))" "$1" | tr -d ' \n'
}

# Raise the flashlight from Sony's 25 mA to 150 mA (total for both LEDs): chip_vr_torch_turnon
# passes a fixed 25000 uA to chip_torch_set_current. Point its branch 2 bytes earlier and
# replace the two no-op branches and the 25000 load with a 150000 load (the XDA
# "low flashlight brightness fix" by S-trace). Patches nothing unless all the bytes match.
function torch_150ma() {
    local file="$1" branch="$2" old_branch="$3" new_branch="$4" load="$5" old_load="$6" new_load="$7"
    if [ "$(hex_at "$file" "$branch" "$old_branch")" != "$old_branch" ] ||
            [ "$(hex_at "$file" "$load" "$old_load")" != "$old_load" ]; then
        echo "${file##*/}: not the expected libcameralight, flashlight left at 25 mA" >&2
        return 0
    fi
    printf "$(sed 's/../\\x&/g' <<< "$new_branch")" | dd of="$file" bs=1 seek="$(( branch ))" conv=notrunc status=none
    printf "$(sed 's/../\\x&/g' <<< "$new_load")" | dd of="$file" bs=1 seek="$(( load ))" conv=notrunc status=none
}

function blob_fixup() {
    case "${1}" in
    vendor/bin/sony-modem-switcher)
        # Read the modem configs from /vendor/modemconf, and the selected config from vendor props
        # (ModemConfig's persist.vendor.somc.cust.modemX, copied by init.qcom.rc)
        sed -i "s/\/oem\/modem-config\/%s\/modem.conf/\/vendor\/modemconf\/%s\/modem.conf/" "${2}"
        sed -i "s/\/oem\/modem-config\/modem.conf/\/vendor\/modemconf\/modem.conf/" "${2}"
        sed -i -r 's/persist\.somc\.cust\.modem(0|1)\x00/persist.vendor.somc.sim\1\x00/' "${2}"
        ;;
    vendor/etc/init/init.sony-modem-switcher.rc)
        sed -i "s/\/system\/bin\/sony-modem-switcher/\/vendor\/bin\/sony-modem-switcher/" "${2}"
        sed -i -r 's/persist\.somc\.cust\.modem(0|1)/persist.vendor.somc.sim\1/' "${2}"
        ;;
    vendor/etc/acdbdata/Sony_tama_Global_cal.acdb)
        # Play music (app type 0x11130) through Qualcomm's SA+ chain (0x1000ffff) instead of
        # Sony's (0x10002101). It has the equalizer, bass boost and virtualizer, and it is the
        # only one the kernel lets them run on.
        LC_ALL=C sed -i "s/\x30\x11\x01\x00\x01\x21\x00\x10/\x30\x11\x01\x00\xff\xff\x00\x10/" "${2}"
        ;;
    vendor/lib/libcameralight.so)
        torch_150ma "${2}" 0x64e2 36 35 0x6550 00e0ffe746f2a810 44f6f010c0f20200
        ;;
    vendor/lib64/libcameralight.so)
        torch_150ma "${2}" 0x7330 e0 c0 0x73e8 020000140100001400358cd2 003e89d24000a0f21f2003d5
        ;;
    esac
}

# Default to sanitizing the vendor folder before extraction
CLEAN_VENDOR=true

ONLY_COMMON=
SECTION=
KANG=

while [ "${#}" -gt 0 ]; do
    case "${1}" in
        -o | --only-common )
                ONLY_COMMON=false
                ;;
        -n | --no-cleanup )
                CLEAN_VENDOR=false
                ;;
        -k | --kang )
                KANG="--kang"
                ;;
        -s | --section )
                SECTION="${2}"; shift
                CLEAN_VENDOR=false
                ;;
        * )
                SRC="${1}"
                ;;
    esac
    shift
done

if [ -z "${SRC}" ]; then
    SRC="adb"
fi

# Initialize the helper for common device
setup_vendor "${DEVICE_COMMON}" "${VENDOR}" "${LINEAGE_ROOT}" true "${CLEAN_VENDOR}"

extract "${MY_DIR}/proprietary-files.txt" "${SRC}" \
        "${KANG}" --section "${SECTION}"

if [ -z "${ONLY_COMMON}" ] && [ -s "${MY_DIR}/../${DEVICE}/proprietary-files.txt" ]; then
    # Reinitialize the helper for device
    source "${MY_DIR}/../${DEVICE}/extract-files.sh"
    setup_vendor "${DEVICE}" "${VENDOR}" "${LINEAGE_ROOT}" false "${CLEAN_VENDOR}"

    extract "${MY_DIR}/../${DEVICE}/proprietary-files.txt" "${SRC}" \
            "${KANG}" --section "${SECTION}"
fi

"${MY_DIR}/setup-makefiles.sh"
