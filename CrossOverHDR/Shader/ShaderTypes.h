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
    int   algorithm;               // 0=parametric, 1=gamma, 2=reinhard, 3=local

    // Local luminance (algorithm 3 only)
    int   localSampleRadius;       // Neighbourhood radius in pixels

    // Display info
    float edrHeadroom;             // Current EDR headroom from NSScreen query (e.g. 3.2)

    // Texture dimensions (for local sampling)
    unsigned int textureWidth;
    unsigned int textureHeight;
} HDRParams;

#endif /* ShaderTypes_h */
