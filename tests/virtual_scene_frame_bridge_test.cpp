// SPDX-License-Identifier: GPL-2.0-or-later
#include "virtual_scene_frame_bridge.h"

#include <array>
#include <cassert>
#include <cstddef>
#include <cstdint>
#include <iostream>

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

    assert(kernarium_virtual_scene_copy_latest_nv12(
        nullptr, 0, nullptr, nullptr, 0, nullptr, nullptr, nullptr, nullptr, nullptr) == -1);
    assert(kernarium_virtual_scene_copy_latest_nv12(
        sourceY.data(), sourceY.size(), new std::size_t{}, sourceUV.data(), sourceUV.size(),
        new std::size_t{}, new std::uint32_t{}, new std::uint32_t{}, new std::uint64_t{},
        new std::uint64_t{}) == 1);

    assert(kernarium_virtual_scene_publish_nv12(
        sourceY.data(), yStride, sourceUV.data(), uvStride, width, height, 123456) == 0);

    std::array<std::uint8_t, yStride * height> copiedY {};
    std::array<std::uint8_t, uvStride * (height / 2)> copiedUV {};
    std::size_t copiedYStride = 0;
    std::size_t copiedUVStride = 0;
    std::uint32_t copiedWidth = 0;
    std::uint32_t copiedHeight = 0;
    std::uint64_t timestamp = 0;
    std::uint64_t sequence = 0;

    assert(kernarium_virtual_scene_copy_latest_nv12(
        copiedY.data(), copiedY.size(), &copiedYStride,
        copiedUV.data(), copiedUV.size(), &copiedUVStride,
        &copiedWidth, &copiedHeight, &timestamp, &sequence) == 0);
    assert(copiedY == sourceY);
    assert(copiedUV == sourceUV);
    assert(copiedYStride == yStride && copiedUVStride == uvStride);
    assert(copiedWidth == width && copiedHeight == height);
    assert(timestamp == 123456 && sequence != 0);

    std::array<std::uint8_t, 1> tooSmall {};
    assert(kernarium_virtual_scene_copy_latest_nv12(
        tooSmall.data(), tooSmall.size(), &copiedYStride,
        copiedUV.data(), copiedUV.size(), &copiedUVStride,
        &copiedWidth, &copiedHeight, &timestamp, &sequence) == -2);

    assert(kernarium_virtual_scene_publish_nv12(
        sourceY.data(), yStride, sourceUV.data(), uvStride, 3, height, 1) == -1);
    assert(kernarium_virtual_scene_publish_nv12(
        sourceY.data(), 3, sourceUV.data(), uvStride, width, height, 1) == -1);
    assert(kernarium_virtual_scene_publish_nv12(
        nullptr, yStride, sourceUV.data(), uvStride, width, height, 1) == -1);

    const auto firstSequence = sequence;
    kernarium_virtual_scene_clear_frames();
    assert(kernarium_virtual_scene_frame_sequence() == 0);
    assert(kernarium_virtual_scene_copy_latest_nv12(
        copiedY.data(), copiedY.size(), &copiedYStride,
        copiedUV.data(), copiedUV.size(), &copiedUVStride,
        &copiedWidth, &copiedHeight, &timestamp, &sequence) == 1);

    assert(kernarium_virtual_scene_publish_nv12(
        sourceY.data(), yStride, sourceUV.data(), uvStride, width, height, 234567) == 0);
    assert(kernarium_virtual_scene_copy_latest_nv12(
        copiedY.data(), copiedY.size(), &copiedYStride,
        copiedUV.data(), copiedUV.size(), &copiedUVStride,
        &copiedWidth, &copiedHeight, &timestamp, &sequence) == 0);
    assert(sequence > firstSequence);
    assert(timestamp == 234567);

    kernarium_virtual_scene_clear_frames();
    std::cout << "virtual scene frame bridge tests passed\\n";
}
