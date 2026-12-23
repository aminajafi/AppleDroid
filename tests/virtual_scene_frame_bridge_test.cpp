// SPDX-License-Identifier: GPL-2.0-or-later
#include "virtual_scene_frame_bridge.h"

#include <algorithm>
#include <array>
#include <atomic>
#include <cassert>
#include <cstddef>
#include <cstdint>
#include <iostream>
#include <thread>

int main()
{
    constexpr std::uint32_t width = 4;
    constexpr std::uint32_t height = 4;
    constexpr std::size_t yStride = 8;
    constexpr std::size_t uvStride = 8;

    std::array<std::uint8_t, yStride * height> sourceY {};
    std::array<std::uint8_t, uvStride * (height / 2)> sourceUV {};
    for (std::size_t i = 0; i < sourceY.size(); ++i) sourceY[i] = std::uint8_t(i + 1);
    for (std::size_t i = 0; i < sourceUV.size(); ++i) sourceUV[i] = std::uint8_t(200 + i);

    std::size_t yStrideOut = 0, uvStrideOut = 0;
    std::uint32_t widthOut = 0, heightOut = 0;
    std::uint64_t timestampOut = 0, sequenceOut = 0;
    assert(kernarium_virtual_scene_copy_latest_nv12(
        nullptr, 0, nullptr, nullptr, 0, nullptr, nullptr, nullptr, nullptr, nullptr) == -1);
    assert(kernarium_virtual_scene_copy_latest_nv12(
        sourceY.data(), sourceY.size(), &yStrideOut, sourceUV.data(), sourceUV.size(),
        &uvStrideOut, &widthOut, &heightOut, &timestampOut, &sequenceOut) == 1);

    assert(kernarium_virtual_scene_publish_nv12(
        sourceY.data(), yStride, sourceUV.data(), uvStride, width, height, 123456) == 0);

    std::array<std::uint8_t, yStride * height> copiedY {};
    std::array<std::uint8_t, uvStride * (height / 2)> copiedUV {};
    assert(kernarium_virtual_scene_copy_latest_nv12(
        copiedY.data(), copiedY.size(), &yStrideOut,
        copiedUV.data(), copiedUV.size(), &uvStrideOut,
        &widthOut, &heightOut, &timestampOut, &sequenceOut) == 0);
    assert(copiedY == sourceY && copiedUV == sourceUV);
    assert(yStrideOut == yStride && uvStrideOut == uvStride);
    assert(widthOut == width && heightOut == height);
    assert(timestampOut == 123456 && sequenceOut != 0);

    // Reading the mailbox repeatedly without a new publish must retain the
    // same sequence; consumers use this to avoid presenting duplicate frames.
    const auto publishedSequence = sequenceOut;
    assert(kernarium_virtual_scene_copy_latest_nv12(
        copiedY.data(), copiedY.size(), &yStrideOut,
        copiedUV.data(), copiedUV.size(), &uvStrideOut,
        &widthOut, &heightOut, &timestampOut, &sequenceOut) == 0);
    assert(sequenceOut == publishedSequence && timestampOut == 123456);

    std::array<std::uint8_t, 1> tooSmall {};
    assert(kernarium_virtual_scene_copy_latest_nv12(
        tooSmall.data(), tooSmall.size(), &yStrideOut,
        copiedUV.data(), copiedUV.size(), &uvStrideOut,
        &widthOut, &heightOut, &timestampOut, &sequenceOut) == -2);

    assert(kernarium_virtual_scene_publish_nv12(
        sourceY.data(), yStride, sourceUV.data(), uvStride, 3, height, 1) == -1);
    assert(kernarium_virtual_scene_publish_nv12(
        sourceY.data(), 3, sourceUV.data(), uvStride, width, height, 1) == -1);
    assert(kernarium_virtual_scene_publish_nv12(
        nullptr, yStride, sourceUV.data(), uvStride, width, height, 1) == -1);

    const auto firstSequence = sequenceOut;
    kernarium_virtual_scene_clear_frames();
    assert(kernarium_virtual_scene_frame_sequence() == 0);
    assert(kernarium_virtual_scene_copy_latest_nv12(
        copiedY.data(), copiedY.size(), &yStrideOut,
        copiedUV.data(), copiedUV.size(), &uvStrideOut,
        &widthOut, &heightOut, &timestampOut, &sequenceOut) == 1);

    assert(kernarium_virtual_scene_publish_nv12(
        sourceY.data(), yStride, sourceUV.data(), uvStride, width, height, 234567) == 0);
    assert(kernarium_virtual_scene_copy_latest_nv12(
        copiedY.data(), copiedY.size(), &yStrideOut,
        copiedUV.data(), copiedUV.size(), &uvStrideOut,
        &widthOut, &heightOut, &timestampOut, &sequenceOut) == 0);
    assert(sequenceOut > firstSequence && timestampOut == 234567);

    kernarium_virtual_scene_clear_frames();

    // Concurrent producer/consumer stress: every observed pair of NV12 planes
    // must come from one publication, never a mixture of two frames.
    constexpr std::size_t stressYSize = 8 * 8;
    constexpr std::size_t stressUVSize = 8 * 4;
    std::atomic<bool> producerDone {false};
    std::atomic<bool> coherentSnapshots {true};
    std::thread producer([&] {
        std::array<std::uint8_t, stressYSize> y {};
        std::array<std::uint8_t, stressUVSize> uv {};
        for (unsigned generation = 1; generation <= 2000; ++generation) {
            const auto value = static_cast<std::uint8_t>((generation % 200) + 1);
            y.fill(value);
            uv.fill(static_cast<std::uint8_t>(value ^ 0x5a));
            if (kernarium_virtual_scene_publish_nv12(
                    y.data(), 8, uv.data(), 8, 8, 8, generation) != 0) {
                coherentSnapshots.store(false);
                break;
            }
        }
        producerDone.store(true);
    });

    std::array<std::uint8_t, stressYSize> readY {};
    std::array<std::uint8_t, stressUVSize> readUV {};
    std::uint64_t lastStressSequence = 0;
    unsigned observedSnapshots = 0;
    do {
        std::size_t readYStride = 0, readUVStride = 0;
        std::uint32_t readWidth = 0, readHeight = 0;
        std::uint64_t readTimestamp = 0, readSequence = 0;
        const int result = kernarium_virtual_scene_copy_latest_nv12(
            readY.data(), readY.size(), &readYStride,
            readUV.data(), readUV.size(), &readUVStride,
            &readWidth, &readHeight, &readTimestamp, &readSequence);
        if (result == 0) {
            const auto value = readY.front();
            const bool yCoherent = std::all_of(readY.begin(), readY.end(),
                [value](std::uint8_t byte) { return byte == value; });
            const auto expectedUV = static_cast<std::uint8_t>(value ^ 0x5a);
            const bool uvCoherent = std::all_of(readUV.begin(), readUV.end(),
                [expectedUV](std::uint8_t byte) { return byte == expectedUV; });
            if (!yCoherent || !uvCoherent || readWidth != 8 || readHeight != 8 ||
                readYStride != 8 || readUVStride != 8 || readSequence < lastStressSequence) {
                coherentSnapshots.store(false);
                break;
            }
            lastStressSequence = readSequence;
            ++observedSnapshots;
        } else if (result != 1) {
            coherentSnapshots.store(false);
            break;
        }
    } while (!producerDone.load());

    producer.join();
    assert(coherentSnapshots.load());
    assert(observedSnapshots > 0);
    std::cout << "virtual scene frame bridge tests passed\n";
}
