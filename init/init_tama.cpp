/*
 * Copyright (C) 2026 The LineageOS Project
 *
 * Licensed under the Apache License, Version 2.0 (the "License");
 * you may not use this file except in compliance with the License.
 * You may obtain a copy of the License at
 *
 *      http://www.apache.org/licenses/LICENSE-2.0
 *
 * Unless required by applicable law or agreed to in writing, software
 * distributed under the License is distributed on an "AS IS" BASIS,
 * WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
 * See the License for the specific language governing permissions and
 * limitations under the License.
 */

#include <unistd.h>

#define _REALLY_INCLUDE_SYS__SYSTEM_PROPERTIES_H_
#include <sys/_system_properties.h>

#include <cstring>

#include "sony_variant.h"
#include "vendor_init.h"

namespace {

// The Japanese phones have a Sony NFC chip in place of the NXP one. The kernel looks which one is
// there and only makes that one's device; init.nfc.rc starts the matching service.
void set_nfc_chip() {
    const char* chip = access("/sys/class/misc/cxd224x-i2c", F_OK) == 0 ? "cxd224x" : "pn553";
    __system_property_add("ro.vendor.nfc.chip", strlen("ro.vendor.nfc.chip"), chip, strlen(chip));
    // libnfc_nci_jni has to put cards to sleep itself with this chip
    if (strcmp(chip, "cxd224x") == 0) {
        __system_property_add("ro.hardware.nfc_nci", strlen("ro.hardware.nfc_nci"), chip,
                              strlen(chip));
    }
}

}  // namespace

void vendor_load_properties() {
    if (access("/system/bin/recovery", F_OK) == 0) {
        return;
    }

    set_nfc_chip();

    // The build uses the H8324 fingerprint; report the real variant (H8314, H8324, ...)
    // as the device and product name.
    sony_set_variant_device_name();

    // ro.sony.variant, and "<marketing name> (<variant>)" as the model.
    sony_load_variant_properties();
}
