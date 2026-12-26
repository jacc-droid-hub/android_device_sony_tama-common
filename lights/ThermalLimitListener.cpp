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

#define LOG_TAG "LightsService"

#include "ThermalLimitListener.h"

#include <android-base/logging.h>
#include <android-base/unique_fd.h>
#include <cutils/sockets.h>
#include <errno.h>
#include <string.h>
#include <sys/socket.h>
#include <sys/time.h>
#include <unistd.h>
#include <thread>

namespace android {
namespace hardware {
namespace light {
namespace V2_0 {
namespace implementation {

namespace {

// What liblights-core sends: a light_state_t followed by the light's name
struct IlluminationRequest {
    uint32_t color;
    int32_t flashMode;
    int32_t flashOnMs;
    int32_t flashOffMs;
    int32_t brightnessMode;
    char id[32];
};
static_assert(sizeof(IlluminationRequest) == 52, "must match liblights-core");

void listenForLimits(int serverFd, sp<Light> light) {
    while (true) {
        base::unique_fd client(
                TEMP_FAILURE_RETRY(accept4(serverFd, nullptr, nullptr, SOCK_CLOEXEC)));
        if (client < 0) {
            PLOG(ERROR) << "Cannot accept illumination client";
            sleep(1);
            continue;
        }

        // Don't let a silent client block the next one
        struct timeval timeout = {.tv_sec = 1, .tv_usec = 0};
        setsockopt(client, SOL_SOCKET, SO_RCVTIMEO, &timeout, sizeof(timeout));

        IlluminationRequest request;
        ssize_t size = TEMP_FAILURE_RETRY(recv(client, &request, sizeof(request), MSG_WAITALL));
        if (size != static_cast<ssize_t>(sizeof(request)) ||
            strncmp(request.id, "thermal", sizeof(request.id)) != 0) {
            continue;
        }

        // The limit is repeated in all three color bytes. 0 would turn the screen off.
        int limit = request.color & 0xff;
        if (limit > 0) {
            light->setThermalLimit(limit);
        }
    }
}

}  // anonymous namespace

void startThermalLimitListener(const sp<Light>& light) {
    int fd = android_get_control_socket("illumination");
    if (fd < 0 || listen(fd, 4) < 0) {
        PLOG(ERROR) << "No illumination socket, the screen won't dim when hot";
        return;
    }
    std::thread(listenForLimits, fd, light).detach();
}

}  // namespace implementation
}  // namespace V2_0
}  // namespace light
}  // namespace hardware
}  // namespace android
