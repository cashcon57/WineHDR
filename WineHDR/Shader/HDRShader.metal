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
    float baseExpand = smoothstep(0.0, 1.0, t);
    float highExpand = smoothstep(highThresh, 1.0, lum);
    return mix(baseExpand, 1.0, highExpand * 0.6);
}

// Reinhard inverse (scalar): recovers pre-tonemapped luminance assuming Reinhard was applied
float reinhardInverse(float x) {
    float clamped = clamp(x, 0.0, 0.999);
    return clamped / (1.0 - clamped);
}

// ─────────────────────────────────────────────────────────────────────────────
// OKLAB COLOR SPACE — perceptually uniform, hue-preserving saturation ops
// Matrices adapted for Display P3 primaries (not sRGB) since ScreenCaptureKit
// delivers extendedLinearDisplayP3. The LMS↔Lab rotation is unchanged.
// ─────────────────────────────────────────────────────────────────────────────

float3 linearToOklab(float3 c) {
    // Display P3 linear → LMS
    float l = 0.4813798544 * c.r + 0.4621183697 * c.g + 0.0565017758 * c.b;
    float m = 0.2288319449 * c.r + 0.6532168128 * c.g + 0.1179512422 * c.b;
    float s = 0.0839457557 * c.r + 0.2241652689 * c.g + 0.6918889754 * c.b;
    float l_ = pow(max(l, 0.0), 1.0 / 3.0);
    float m_ = pow(max(m, 0.0), 1.0 / 3.0);
    float s_ = pow(max(s, 0.0), 1.0 / 3.0);
    // LMS cube root → Oklab (unchanged from standard Oklab)
    return float3(
        0.2104542553 * l_ + 0.7936177850 * m_ - 0.0040720468 * s_,
        1.9779984951 * l_ - 2.4285922050 * m_ + 0.4505937099 * s_,
        0.0259040371 * l_ + 0.7827717662 * m_ - 0.8086757660 * s_
    );
}

float3 oklabToLinear(float3 lab) {
    // Oklab → LMS cube root (unchanged from standard Oklab)
    float l_ = lab.x + 0.3963377774 * lab.y + 0.2158037573 * lab.z;
    float m_ = lab.x - 0.1055613458 * lab.y - 0.0638541728 * lab.z;
    float s_ = lab.x - 0.0894841775 * lab.y - 1.2914855480 * lab.z;
    // LMS → Display P3 linear
    return float3(
        +3.1277689867 * l_*l_*l_ - 2.2571357955 * m_*m_*m_ + 0.1293668086 * s_*s_*s_,
        -1.0910090474 * l_*l_*l_ + 2.4133317583 * m_*m_*m_ - 0.3223227107 * s_*s_*s_,
        -0.0260108132 * l_*l_*l_ - 0.5080413257 * m_*m_*m_ + 1.5340521389 * s_*s_*s_
    );
}

// ─────────────────────────────────────────────────────────────────────────────
// NOISE FUNCTIONS
// ─────────────────────────────────────────────────────────────────────────────

float interleavedGradientNoise(float2 position, uint frame) {
    // Decorrelate temporal offsets on x and y axes independently
    float2 p = position + float2(5.588238 * float(frame % 64),
                                 3.141593 * float((frame + 17) % 64));
    float3 magic = float3(0.06711056, 0.00583715, 52.9829189);
    return fract(magic.z * fract(dot(p, magic.xy)));
}

// Triangle-distributed noise: smoother perceptual dithering than uniform
float triangleNoise(float2 position, uint frame) {
    float n1 = interleavedGradientNoise(position, frame);
    float n2 = interleavedGradientNoise(position + float2(47.141, 117.463), frame);
    return n1 + n2 - 1.0; // Range [-1, 1], triangle distribution centered at 0
}

// ─────────────────────────────────────────────────────────────────────────────
// PRE-EXPANSION DEBANDING (libplacebo-inspired)
// Detects 8-bit quantization staircase gradients and smooths them BEFORE
// HDR expansion amplifies them into visible banding.
//
// Algorithm: Sample 4 random-ish points at configurable radius. If the
// center pixel's luminance is within `threshold` of the samples' average,
// it's likely a band boundary — replace with the average. Then add a
// small amount of grain to prevent re-quantization.
// ─────────────────────────────────────────────────────────────────────────────

float3 applyDebanding(float3 rgb, uint2 gid, texture2d<float, access::sample> tex,
                      HDRParams params) {
    constexpr sampler s(filter::linear, address::clamp_to_edge);
    float2 texSize = float2(params.textureWidth, params.textureHeight);
    float2 center = (float2(gid) + 0.5) / texSize;

    // Generate 4 pseudo-random angular offsets from pixel position + frame
    // This produces different sample patterns per pixel AND per frame,
    // so the debanding averages out temporally (no static pattern visible)
    float seed = interleavedGradientNoise(float2(gid), params.frameCounter);
    float radius = float(params.debandRadius);

    // 4 sample points at evenly-spaced angles, rotated by the seed
    float3 sum = float3(0.0);
    float centerLum = luminance(rgb);

    for (int i = 0; i < 4; i++) {
        float angle = (float(i) + seed) * (M_PI_F / 2.0); // 4 points, 90° apart
        float2 offset = float2(cos(angle), sin(angle)) * radius / texSize;
        float3 sampleRGB = tex.sample(s, center + offset).rgb;
        sum += sampleRGB;
    }
    float3 avg = sum * 0.25;
    float avgLum = luminance(avg);

    // Only smooth if center pixel is within threshold of neighborhood average
    // This preserves real edges while smoothing flat gradient bands
    float diff = abs(centerLum - avgLum);
    float blend = smoothstep(params.debandThreshold, 0.0, diff);

    // Fade out debanding in dark areas — banding is less visible in shadows,
    // and temporal noise there causes visible flicker since the eye is very
    // sensitive to changes in dark regions.
    float darkFade = smoothstep(0.01, 0.12, centerLum);
    blend *= darkFade;

    float3 debanded = mix(rgb, avg, blend);

    // Add grain to prevent re-quantization of the smoothed gradient
    // Scale by luminance so dark areas get virtually no grain (prevents flicker)
    if (params.debandGrain > 0.0) {
        float gr = triangleNoise(float2(gid), params.frameCounter);
        float gg = triangleNoise(float2(gid) + float2(37.7, 0.0), params.frameCounter);
        float gb = triangleNoise(float2(gid) + float2(0.0, 37.7), params.frameCounter);
        debanded += float3(gr, gg, gb) * params.debandGrain * darkFade;
    }

    return debanded;
}

// ─────────────────────────────────────────────────────────────────────────────
// POST-EXPANSION DITHERING
// Enhanced: scales amplitude by the actual expansion ratio so areas
// stretched more (bright highlights) get proportionally stronger noise.
// ─────────────────────────────────────────────────────────────────────────────

float3 applyDithering(float3 original, float3 expanded, float2 position,
                      uint frameCounter, float strength) {
    // Per-channel decorrelated triangle noise — eliminates chromatic banding
    float nr = triangleNoise(position, frameCounter);
    float ng = triangleNoise(position + float2(13.37, 0.0), frameCounter);
    float nb = triangleNoise(position + float2(0.0, 13.37), frameCounter);

    // Compute how much this pixel was expanded
    float origLum = dot(original, float3(0.2126, 0.7152, 0.0722));
    float expLum = dot(expanded, float3(0.2126, 0.7152, 0.0722));
    float expansionRatio = (origLum > 0.001) ? (expLum / origLum) : 1.0;

    // Base amplitude: one 8-bit step. Scale by expansion ratio so the noise
    // covers the stretched quantization steps, not just the original ones.
    // Use origLum directly (floor at 0.03) — dark areas get very little noise
    // to prevent visible temporal flicker in shadows.
    float amplitude = (1.0 / 255.0) * max(expansionRatio, 1.0) * max(origLum, 0.03) * strength;

    // Clamp amplitude to avoid excessive noise in extreme highlights
    amplitude = min(amplitude, 0.015);

    return expanded + float3(nr, ng, nb) * amplitude;
}

// ─────────────────────────────────────────────────────────────────────────────
// UI PROTECTION
// Detects flat bright regions (menus, HUDs, subtitles) and suppresses
// expansion. Prevents the "glowing UI" problem.
// ─────────────────────────────────────────────────────────────────────────────

float computeUIProtectionMask(float3 rgb, float2 coords,
                               texture2d<float, access::sample> tex,
                               HDRParams params) {
    float pixelLum = luminance(rgb);
    if (pixelLum < params.uiBrightnessThreshold) return 0.0;

    float minChan = min(rgb.r, min(rgb.g, rgb.b));
    float isNearWhite = smoothstep(0.85, 0.95, minChan);

    constexpr sampler s(filter::linear, address::clamp_to_edge);
    float2 texelSize = float2(1.0 / float(params.textureWidth), 1.0 / float(params.textureHeight));

    float sumLum = 0.0;
    float sumLumSq = 0.0;
    int count = 0;
    for (int y = -2; y <= 2; y++) {
        for (int x = -2; x <= 2; x++) {
            float2 offset = float2(x, y) * texelSize * 2.0;
            float sLum = luminance(tex.sample(s, coords + offset).rgb);
            sumLum += sLum;
            sumLumSq += sLum * sLum;
            count++;
        }
    }
    float meanLum = sumLum / float(count);
    float variance = (sumLumSq / float(count)) - (meanLum * meanLum);
    float isFlat = 1.0 - smoothstep(0.0, params.uiVarianceThreshold, variance);
    return isNearWhite * isFlat;
}

// ─────────────────────────────────────────────────────────────────────────────
// ALGORITHM 0: PARAMETRIC ROLL-OFF (DEFAULT)
// Leaves shadows untouched, gently lifts upper-mids, aggressively expands
// specular highlights into EDR. Uses Oklab for hue-preserving saturation.
// ─────────────────────────────────────────────────────────────────────────────
float3 parametricRolloff(float3 rgb, HDRParams params) {
    float lum = luminance(rgb);
    float expandFactor = smoothExpansion(lum, params.midtonesThreshold, params.highlightThreshold);
    expandFactor *= params.expansionIntensity;
    float targetLum = lum * (1.0 + expandFactor * (params.edrTargetMultiplier - 1.0));
    float3 result = (lum > 0.001) ? (rgb * (targetLum / lum)) : rgb;

    if (params.preserveShadowDetail && lum < 0.05) {
        float shadowLift = smoothstep(0.05, 0.0, lum) * 0.015;
        result += float3(shadowLift);
    }

    return result;
}

// ─────────────────────────────────────────────────────────────────────────────
// ALGORITHM 1: GAMMA EXPANSION (FAST)
// ─────────────────────────────────────────────────────────────────────────────
float3 gammaExpansion(float3 rgb, HDRParams params) {
    float gamma = 1.0 - (params.expansionIntensity * 0.25);
    float3 expanded = pow(max(rgb, float3(0.0)), float3(gamma)) * params.edrTargetMultiplier;
    // mix: intensity=0 returns original, intensity=1 returns full expansion
    return mix(rgb, expanded, params.expansionIntensity);
}

// ─────────────────────────────────────────────────────────────────────────────
// ALGORITHM 2: REINHARD INVERSE (FILMIC)
// ─────────────────────────────────────────────────────────────────────────────
float3 reinhardInverseExpand(float3 rgb, HDRParams params) {
    float lum = luminance(rgb);
    float recoveredLum = reinhardInverse(lum);
    float targetLum = mix(lum, recoveredLum * params.edrTargetMultiplier * 0.5, params.expansionIntensity);
    // Scale RGB by luminance ratio (preserves hue)
    float ratio = (lum > 0.001) ? (targetLum / lum) : 1.0;
    return rgb * ratio;
}

// ─────────────────────────────────────────────────────────────────────────────
// ALGORITHM 3: LOCAL LUMINANCE (HIGH QUALITY)
// Context-aware expansion using neighbourhood sampling.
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
            localLum += luminance(tex.sample(s, coords + offset).rgb);
            sampleCount++;
        }
    }
    localLum /= float(sampleCount);

    float pixelLum = luminance(rgb);
    float localSuppression = 1.0 - smoothstep(0.5, 0.9, localLum);
    float expand = smoothExpansion(pixelLum, params.midtonesThreshold, params.highlightThreshold);
    expand *= localSuppression * params.expansionIntensity;
    float targetLum = pixelLum * (1.0 + expand * (params.edrTargetMultiplier - 1.0));
    float3 result = (pixelLum > 0.001) ? (rgb * (targetLum / pixelLum)) : rgb;
    return result;
}

// ─────────────────────────────────────────────────────────────────────────────
// ALGORITHM 4: BT.2446 METHOD A (ITU STANDARD)
// International standard for SDR→HDR conversion.
// Linear 1:1 below breakpoint, S-curve expansion above.
// Luminance-preserving RGB scaling.
// ─────────────────────────────────────────────────────────────────────────────
float3 bt2446aExpand(float3 rgb, HDRParams params) {
    float ySdr = luminance(rgb);
    float targetPeakNits = params.edrTargetMultiplier * 203.0;
    float sdrRefNits = 203.0;

    float pHdr = 1.0 + 32.0 * pow(targetPeakNits / 10000.0, 1.0 / 2.4);
    float pSdr = 1.0 + 32.0 * pow(sdrRefNits / 10000.0, 1.0 / 2.4);

    float yPrime = pow(clamp(ySdr, 0.0, 1.0), 1.0 / 2.4);
    float yC = (pSdr > 1.001) ? log(yPrime * (pSdr - 1.0) + 1.0) / log(pSdr) : yPrime;

    // Piecewise inverse with breakpoint at ~58%
    float bp = 0.58;
    float yP1 = yC;
    float yP2 = yC * yC * 1.5 - yC * 0.5;
    float yP = (yC <= bp) ? yP1 : mix(yP1, yP2, smoothstep(bp, 1.0, yC));
    yP = mix(yC, yP, params.expansionIntensity);

    float yHdr = (pHdr > 1.001) ? (pow(pHdr, yP) - 1.0) / (pHdr - 1.0) : yP;
    yHdr = pow(clamp(yHdr, 0.0, 1.0), 2.4);
    float edrValue = yHdr * (targetPeakNits / sdrRefNits);

    float ratio = (ySdr > 0.001) ? (edrValue / ySdr) : 1.0;
    float3 result = rgb * ratio;

    if (params.preserveShadowDetail && ySdr < 0.05) {
        float shadowLift = smoothstep(0.05, 0.0, ySdr) * 0.01;
        result += float3(shadowLift);
    }
    return result;
}

// ─────────────────────────────────────────────────────────────────────────────
// ALGORITHM 5: PQ BOOST (PERCEPTUAL — BEST QUALITY)
// Uses the PQ (ST.2084) perceptual quantizer curve for expansion.
// PQ is perceptually uniform: shadows barely change, midtones shift
// moderately, highlights expand dramatically — the most natural-looking
// expansion. Based on SpecialK's "Perceptual Boost" technique.
// ─────────────────────────────────────────────────────────────────────────────

// PQ (ST.2084) constants
constant float PQ_m1 = 0.1593017578125;      // 2610/16384
constant float PQ_m2 = 78.84375;             // 2523/32 * 128
constant float PQ_c1 = 0.8359375;            // 3424/4096
constant float PQ_c2 = 18.8515625;           // 2413/128
constant float PQ_c3 = 18.6875;              // 2392/128

// Linear luminance → PQ code value (0–1), normalized to peakNits
float linearToPQ(float Y, float peakNits) {
    float Yn = max(Y * (10000.0 / peakNits), 0.0);
    float Ym1 = pow(Yn / 10000.0, PQ_m1);
    return pow((PQ_c1 + PQ_c2 * Ym1) / (1.0 + PQ_c3 * Ym1), PQ_m2);
}

// PQ code value (0–1) → linear luminance, normalized from peakNits
float pqToLinear(float N, float peakNits) {
    float Nm2 = pow(max(N, 0.0), 1.0 / PQ_m2);
    float num = max(Nm2 - PQ_c1, 0.0);
    float den = PQ_c2 - PQ_c3 * Nm2;
    float Y = 10000.0 * pow(num / max(den, 1e-6), 1.0 / PQ_m1);
    return Y * (peakNits / 10000.0);
}

float3 pqBoostExpand(float3 rgb, HDRParams params) {
    float sdrPeakNits = 203.0;
    float hdrPeakNits = params.edrTargetMultiplier * 203.0;

    // Encode SDR luminance into PQ space with SDR peak
    float lum = luminance(rgb);
    float pqValue = linearToPQ(lum, sdrPeakNits);

    // Scale the PQ code value — this is the core boost
    // PQ is perceptually uniform, so this linear scale produces natural expansion
    float pqScale = mix(1.0, hdrPeakNits / sdrPeakNits, params.expansionIntensity);
    // Use sqrt for the scale ratio to prevent over-expansion
    pqScale = sqrt(pqScale);
    float pqBoosted = pqValue * pqScale;

    // Decode back to linear with HDR peak
    float hdrLum = pqToLinear(clamp(pqBoosted, 0.0, 1.0), hdrPeakNits);

    // Scale RGB proportionally by luminance ratio (preserves hue)
    float ratio = (lum > 0.001) ? (hdrLum / lum) : 1.0;
    float3 result = rgb * ratio;

    if (params.preserveShadowDetail && lum < 0.05) {
        float shadowLift = smoothstep(0.05, 0.0, lum) * 0.01;
        result += float3(shadowLift);
    }

    return result;
}

// ─────────────────────────────────────────────────────────────────────────────
// DICE LUMINANCE COMPRESSION — soft shoulder instead of hard EDR clamp.
// Exponential roll-off: 1 - exp(-x) asymptotically approaches 1.0,
// preserving relative contrast in over-bright highlights.
// ─────────────────────────────────────────────────────────────────────────────
float diceCompress(float value, float maxOutput, float shoulderStart) {
    if (value <= shoulderStart) return value;
    float compressibleRange = maxOutput - shoulderStart;
    float overshoot = (value - shoulderStart) / compressibleRange;
    float compressed = 1.0 - exp(-overshoot);
    // Scale to lost range
    float lostRange = exp(-maxOutput / compressibleRange);
    float scale = 1.0 / (1.0 - lostRange);
    return shoulderStart + compressibleRange * compressed * scale;
}

float3 diceCompressRGB(float3 color, float maxEDR) {
    // Compress in luminance to preserve hue, then scale RGB
    float lum = luminance(color);
    if (lum <= 0.001) return color;
    float shoulder = maxEDR * 0.7; // Start compressing at 70% of peak
    float compressed = diceCompress(lum, maxEDR, shoulder);
    return color * (compressed / lum);
}

// ─────────────────────────────────────────────────────────────────────────────
// MAIN KERNEL — dispatched as a 2D grid, one thread per output pixel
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
    float2 normalizedCoords = float2(gid) / float2(inputTexture.get_width(), inputTexture.get_height());

    // ── Step 1: Pre-expansion debanding ──
    // Smooth 8-bit quantization staircases BEFORE expansion amplifies them.
    // This is the primary anti-banding measure for compressed video content.
    if (params.enableDebanding) {
        rgb = applyDebanding(rgb, gid, sampleTexture, params);
    }

    // Keep a copy of the (possibly debanded) SDR input for dithering scaling
    float3 sdrInput = rgb;

    // ── Step 2: UI Protection ──
    float uiMask = 0.0;
    if (params.enableUIProtection) {
        uiMask = computeUIProtectionMask(rgb, normalizedCoords, sampleTexture, params);
    }

    // ── Step 3: HDR expansion ──
    float3 result;
    switch (params.algorithm) {
        case 0:  result = parametricRolloff(rgb, params);                                    break;
        case 1:  result = gammaExpansion(rgb, params);                                       break;
        case 2:  result = reinhardInverseExpand(rgb, params);                                break;
        case 3:  result = localLuminanceExpand(rgb, normalizedCoords, sampleTexture, params); break;
        case 4:  result = bt2446aExpand(rgb, params);                                        break;
        case 5:  result = pqBoostExpand(rgb, params);                                        break;
        default: result = pqBoostExpand(rgb, params);                                        break;
    }

    // ── Step 3b: Shared Oklab saturation compensation (all algorithms) ──
    // HDR expansion desaturates highlights (Hunt effect). Compensate by boosting
    // chroma in Oklab space, gated by a highlight mask derived from the SDR input.
    if (params.saturationBoost > 0.0) {
        float sdrLum = luminance(sdrInput);
        float highlightMask = smoothstep(params.highlightThreshold, 1.0, sdrLum);
        if (highlightMask > 0.001) {
            float3 lab = linearToOklab(max(result, float3(0.0)));
            float chroma = length(lab.yz);
            float2 hueDir = (chroma > 0.001) ? normalize(lab.yz) : float2(0.0);
            lab.yz = hueDir * chroma * (1.0 + params.saturationBoost * highlightMask);
            result = oklabToLinear(lab);
        }
    }

    // Blend back to original where UI is detected
    if (uiMask > 0.001) {
        result = mix(result, sdrInput, uiMask);
    }

    // Overlay opacity: blend between original SDR and HDR result
    if (params.overlayOpacity < 0.999) {
        result = mix(sdrInput, result, params.overlayOpacity);
    }

    // ── Step 4: DICE soft compression ──
    float maxEDR = max(params.edrHeadroom, 1.0);
    result = diceCompressRGB(result, maxEDR);

    // ── Step 5: Post-expansion dithering ──
    // Amplitude scaled by how much each pixel was expanded, so stretched
    // quantization steps get proportionally more noise coverage.
    if (params.enableDithering) {
        result = applyDithering(sdrInput, result, float2(gid),
                                params.frameCounter, params.ditheringStrength);
    }

    result = max(result, float3(0.0));
    outputTexture.write(float4(result, pixel.a), gid);
}
