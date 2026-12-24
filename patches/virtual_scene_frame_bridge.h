// SPDX-License-Identifier: GPL-2.0-or-later
#pragma once

#include <stddef.h>
#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

/*
 * Latest-frame mailbox for the virtual-scene camera producer.
 *
 * The producer publishes tightly or padded NV12 planes. The mailbox owns a
 * private copy, so callers may unlock/reuse their pixel buffers immediately.
 * Consumers copy a coherent frame into their own buffers. This is deliberately
 * independent of UIKit/SceneKit and can be consumed by the platform Camera
 * implementation without crossing Swift object lifetimes.
 */
#if defined(__GNUC__) || defined(__clang__)
#define KERNARIUM_VIRTUAL_SCENE_EXPORT __attribute__((used, visibility("default")))
#else
#define KERNARIUM_VIRTUAL_SCENE_EXPORT
#endif

KERNARIUM_VIRTUAL_SCENE_EXPORT int kernarium_virtual_scene_publish_nv12(
    const uint8_t* luma, size_t luma_stride,
    const uint8_t* chroma, size_t chroma_stride,
    uint32_t width, uint32_t height,
    uint64_t timestamp_nanoseconds);

KERNARIUM_VIRTUAL_SCENE_EXPORT int kernarium_virtual_scene_copy_latest_nv12(
    uint8_t* luma, size_t luma_capacity, size_t* luma_stride,
    uint8_t* chroma, size_t chroma_capacity, size_t* chroma_stride,
    uint32_t* width, uint32_t* height,
    uint64_t* timestamp_nanoseconds,
    uint64_t* sequence);

KERNARIUM_VIRTUAL_SCENE_EXPORT uint64_t kernarium_virtual_scene_frame_sequence(void);
KERNARIUM_VIRTUAL_SCENE_EXPORT void kernarium_virtual_scene_clear_frames(void);

#ifdef __cplusplus
}
#endif
