#include <metal_stdlib>
#include "ShaderTypes.h"
using namespace metal;

// ─────────────────────────────────────────────────────────────────────────────
// UTILITY FUNCTIONS
// ─────────────────────────────────────────────────────────────────────────────

// Perceived luminance (BT.709 coefficients — appropriate for sRGB/P3 source)
float luminance(float3 rgb) {
    return dot(rgb, float3(0.2126, 0.7152, 0.0722));
}

// Smooth step between threshold values — avoids hard luminance transitions
float smoothExpansion(float lum, float midThresh, float highThresh) {
    if (lum <= midThresh) return 0.0;
    if (lum >= 1.0) return 1.0;
    float t = (lum - midThresh) / (1.0 - midThresh);
    // Accelerate expansion above highlight threshold
    float baseExpand = smoothstep(0.0, 1.0, t);
    float highExpand = smoothstep(highThresh, 1.0, lum);
    return mix(baseExpand, 1.0, highExpand * 0.6);
}

// Reinhard inverse: recovers pre-tonemapped value assuming Reinhard was applied
// Reinhard: y = x / (1 + x)  →  Inverse: x = y / (1 - y)
// Clamped to prevent infinity at y = 1.0
float3 reinhardInverse(float3 color) {
    float3 clamped = clamp(color, float3(0.0), float3(0.999));
    return clamped / (1.0 - clamped);
}

// Boost saturation in the highlight range using a simple HSL-style approach
float3 boostSaturation(float3 rgb, float amount, float luminanceMask) {
    float lum = luminance(rgb);
    float3 gray = float3(lum);
    // Only boost saturation proportional to how far into the highlight range we are
    return mix(rgb, mix(gray, rgb, 1.0 + amount), luminanceMask);
}

// ─────────────────────────────────────────────────────────────────────────────
// ALGORITHM 0: PARAMETRIC ROLL-OFF (DEFAULT)
//
// The recommended algorithm for XDR MacBook Pros.
//
// Design:
//   - Luminance < midtonesThreshold   → identity (no change)
//   - midtonesThreshold to highlightThreshold → gentle linear lift
//   - highlightThreshold to 1.0       → exponential expansion into EDR range
//   - Output peak → edrTargetMultiplier (e.g. 2.5x reference white)
//
// The expansion is applied to the luminance channel only, then the hue and
// saturation are preserved by scaling RGB proportionally. This prevents
// hue shifts in highlights (a common artifact of naive per-channel expansion).
// ─────────────────────────────────────────────────────────────────────────────
float3 parametricRolloff(float3 rgb, HDRParams params) {
    float lum = luminance(rgb);
    float expandFactor = smoothExpansion(lum, params.midtonesThreshold, params.highlightThreshold);
    expandFactor *= params.expansionIntensity;

    // Map 0→1 expansion factor to 1.0 → edrTargetMultiplier luminance multiplier
    float targetLum = lum * (1.0 + expandFactor * (params.edrTargetMultiplier - 1.0));

    // Scale RGB to match new luminance (preserves hue)
    float3 result = (lum > 0.001) ? (rgb * (targetLum / lum)) : rgb;

    // Optional shadow detail preservation: very slight lift of near-blacks
    if (params.preserveShadowDetail && lum < 0.05) {
        float shadowLift = (0.05 - lum) / 0.05 * 0.02; // max 2% lift
        result += float3(shadowLift);
    }

    // Saturation boost in highlight region
    if (params.saturationBoost > 0.0) {
        float highlightMask = smoothstep(params.highlightThreshold, 1.0, lum);
        result = boostSaturation(result, params.saturationBoost, highlightMask);
    }

    return result;
}

// ─────────────────────────────────────────────────────────────────────────────
// ALGORITHM 1: GAMMA EXPANSION (FAST)
//
// Simple power curve applied to the full luminance range.
// gamma < 1.0 brightens; use values around 0.7–0.85.
// Fast but can blow out uniformly bright scenes.
// ─────────────────────────────────────────────────────────────────────────────
float3 gammaExpansion(float3 rgb, HDRParams params) {
    float gamma = 1.0 - (params.expansionIntensity * 0.25);
    float3 expanded = pow(max(rgb, float3(0.0)), float3(gamma));
    return expanded * params.edrTargetMultiplier * params.expansionIntensity;
}

// ─────────────────────────────────────────────────────────────────────────────
// ALGORITHM 2: REINHARD INVERSE (FILMIC)
//
// Best for games that apply Reinhard tonemapping (common in RPGs, open-world).
// Attempts to reverse the tonemap before expanding into EDR range.
// ─────────────────────────────────────────────────────────────────────────────
float3 reinhardInverseExpand(float3 rgb, HDRParams params) {
    float3 recovered = reinhardInverse(rgb);
    float3 expanded = mix(rgb, recovered * params.edrTargetMultiplier * 0.5, params.expansionIntensity);
    return expanded;
}

// ─────────────────────────────────────────────────────────────────────────────
// ALGORITHM 3: LOCAL LUMINANCE (HIGH QUALITY)
//
// Samples a neighbourhood around each pixel to compute local average luminance.
// Uses local context to decide expansion aggressiveness — avoids blowing out
// uniformly bright scenes (HUD elements, menus, bright daylight).
//
// GPU cost: O(radius²) texture samples per pixel. Use radius 2–4 max.
// ─────────────────────────────────────────────────────────────────────────────
float3 localLuminanceExpand(float3 rgb, float2 coords, texture2d<float, access::sample> tex,
                            HDRParams params) {
    constexpr sampler s(filter::linear, address::clamp_to_edge);

    float localLum = 0.0;
    int radius = params.localSampleRadius;
    int sampleCount = 0;
    float2 texelSize = float2(1.0 / float(params.textureWidth), 1.0 / float(params.textureHeight));

    for (int y = -radius; y <= radius; y++) {
        for (int x = -radius; x <= radius; x++) {
            float2 offset = float2(x, y) * texelSize;
            float3 neighborSample = tex.sample(s, coords + offset).rgb;
            localLum += luminance(neighborSample);
            sampleCount++;
        }
    }
    localLum /= float(sampleCount);

    float pixelLum = luminance(rgb);
    // If local area is already very bright, suppress expansion to avoid blow-out
    float localSuppression = 1.0 - smoothstep(0.5, 0.9, localLum);
    float expand = smoothExpansion(pixelLum, params.midtonesThreshold, params.highlightThreshold);
    expand *= localSuppression * params.expansionIntensity;

    float targetLum = pixelLum * (1.0 + expand * (params.edrTargetMultiplier - 1.0));
    float3 result = (pixelLum > 0.001) ? (rgb * (targetLum / pixelLum)) : rgb;
    return result;
}

// ─────────────────────────────────────────────────────────────────────────────
// MAIN KERNEL
// Dispatched as a 2D grid, one thread per output pixel.
// ─────────────────────────────────────────────────────────────────────────────
kernel void hdrExpand(
    texture2d<float, access::read>    inputTexture  [[texture(0)]],
    texture2d<float, access::write>   outputTexture [[texture(1)]],
    texture2d<float, access::sample>  sampleTexture [[texture(2)]],
    constant HDRParams&               params        [[buffer(0)]],
    uint2                             gid           [[thread_position_in_grid]]
) {
    if (gid.x >= inputTexture.get_width() || gid.y >= inputTexture.get_height()) return;

    float4 pixel = inputTexture.read(gid);
    float3 rgb = pixel.rgb;

    float3 result;
    float2 normalizedCoords = float2(gid) / float2(inputTexture.get_width(), inputTexture.get_height());

    switch (params.algorithm) {
        case 0:
            result = parametricRolloff(rgb, params);
            break;
        case 1:
            result = gammaExpansion(rgb, params);
            break;
        case 2:
            result = reinhardInverseExpand(rgb, params);
            break;
        case 3:
            result = localLuminanceExpand(rgb, normalizedCoords, sampleTexture, params);
            break;
        default:
            result = parametricRolloff(rgb, params);
            break;
    }

    outputTexture.write(float4(result, pixel.a), gid);
}
