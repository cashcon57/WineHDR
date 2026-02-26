#ifndef ShaderTypes_h
#define ShaderTypes_h

#include <simd/simd.h>

typedef struct {
    // Expansion parameters
    float expansionIntensity;      // Master strength multiplier (0.0–1.0)
    float midtonesThreshold;       // Luminance below this: no expansion
    float highlightThreshold;      // Luminance above this: maximum expansion
    float edrTargetMultiplier;     // Peak EDR value to target (1.0–3.2)

    // Color adjustments
    float saturationBoost;         // P3 saturation lift for highlights
    int   preserveShadowDetail;    // Boolean: lift near-black for shadow visibility

    // Algorithm selector
    int   algorithm;               // 0=parametric, 1=gamma, 2=reinhard, 3=local, 4=bt2446a, 5=pqBoost

    // Local luminance (algorithm 3 only)
    int   localSampleRadius;       // Neighbourhood radius in pixels

    // Display info
    float edrHeadroom;             // Current EDR headroom from NSScreen query (e.g. 3.2)

    // Texture dimensions (for local sampling)
    unsigned int textureWidth;
    unsigned int textureHeight;

    // v1.1: Anti-banding dithering
    int   enableDithering;         // Boolean: apply blue noise dithering to combat 8-bit banding
    unsigned int frameCounter;     // For temporal dithering animation
    float ditheringStrength;       // Multiplier for dithering amplitude (1.0 = default)

    // v1.3: Debanding (pre-expansion gradient smoothing)
    int   enableDebanding;         // Boolean: smooth banding artifacts before HDR expansion
    float debandThreshold;         // Max luma difference to consider "same band" (0.0–0.1, default 0.04)
    int   debandRadius;            // Sampling radius in pixels (1–16, default 8)
    float debandGrain;             // Post-deband grain to prevent re-quantization (0.0–0.1, default 0.02)

    // v1.1: UI protection
    int   enableUIProtection;      // Boolean: suppress expansion on flat bright regions (menus/HUDs)
    float uiBrightnessThreshold;   // Pixels above this luminance in flat regions are protected (0.90)
    float uiVarianceThreshold;     // Neighbourhood variance below this = flat region (0.002)

    // v1.2: Overlay blend
    float overlayOpacity;          // Blend: 0 = original SDR, 1 = full HDR expansion
} HDRParams;

#endif /* ShaderTypes_h */
