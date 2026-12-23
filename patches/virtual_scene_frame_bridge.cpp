// SPDX-License-Identifier: GPL-2.0-or-later
#include "virtual_scene_frame_bridge.h"

#include <cstring>
#include <limits>
#include <mutex>
#include <vector>

namespace {
struct Frame {
    uint32_t width {};
    uint32_t height {};
    size_t lumaStride {};
    size_t chromaStride {};
    uint64_t timestamp {};
    uint64_t sequence {};
    std::vector<uint8_t> luma;
    std::vector<uint8_t> chroma;
};

std::mutex frameMutex;
Frame latest;
uint64_t nextSequence = 0;

bool validPlane(size_t stride, uint32_t width, uint32_t rows, size_t& bytes)
{
    if (stride < width || rows == 0 || stride > std::numeric_limits<size_t>::max() / rows)
        return false;
    bytes = stride * rows;
    return bytes <= 64u * 1024u * 1024u;
}
} // namespace

extern "C" int kernarium_virtual_scene_publish_nv12(
    const uint8_t* luma, size_t lumaStride,
    const uint8_t* chroma, size_t chromaStride,
    uint32_t width, uint32_t height, uint64_t timestamp)
{
    if (!luma || !chroma || width < 2 || height < 2 || (width & 1u) || (height & 1u))
        return -1;

    size_t lumaBytes = 0;
    size_t chromaBytes = 0;
    if (!validPlane(lumaStride, width, height, lumaBytes) ||
        !validPlane(chromaStride, width, height / 2, chromaBytes))
        return -1;

    std::lock_guard lock(frameMutex);
    try {
        // Keep one reusable mailbox allocation. The producer's pixel buffer may
        // be unlocked immediately because this copy is complete before return.
        latest.luma.resize(lumaBytes);
        latest.chroma.resize(chromaBytes);
    } catch (...) {
        return -2;
    }

    std::memcpy(latest.luma.data(), luma, lumaBytes);
    std::memcpy(latest.chroma.data(), chroma, chromaBytes);
    latest.width = width;
    latest.height = height;
    latest.lumaStride = lumaStride;
    latest.chromaStride = chromaStride;
    latest.timestamp = timestamp;
    latest.sequence = ++nextSequence;
    return 0;
}

extern "C" int kernarium_virtual_scene_copy_latest_nv12(
    uint8_t* luma, size_t lumaCapacity, size_t* lumaStride,
    uint8_t* chroma, size_t chromaCapacity, size_t* chromaStride,
    uint32_t* width, uint32_t* height, uint64_t* timestamp, uint64_t* sequence)
{
    if (!lumaStride || !chromaStride || !width || !height || !timestamp || !sequence)
        return -1;

    std::lock_guard lock(frameMutex);
    if (latest.sequence == 0)
        return 1;
    if (!luma || !chroma || lumaCapacity < latest.luma.size() ||
        chromaCapacity < latest.chroma.size())
        return -2;

    std::memcpy(luma, latest.luma.data(), latest.luma.size());
    std::memcpy(chroma, latest.chroma.data(), latest.chroma.size());
    *lumaStride = latest.lumaStride;
    *chromaStride = latest.chromaStride;
    *width = latest.width;
    *height = latest.height;
    *timestamp = latest.timestamp;
    *sequence = latest.sequence;
    return 0;
}

extern "C" uint64_t kernarium_virtual_scene_frame_sequence(void)
{
    std::lock_guard lock(frameMutex);
    return latest.sequence;
}

extern "C" void kernarium_virtual_scene_clear_frames(void)
{
    std::lock_guard lock(frameMutex);
    latest = {};
}
