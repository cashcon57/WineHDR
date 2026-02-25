# CrossOver HDR

**Real-time SDR → HDR luminance expansion for CrossOver, Whisky, and Wine game windows on Apple XDR displays.**

CrossOver HDR is a standalone macOS menu bar application that captures any window on screen (specifically CrossOver/Wine game windows), applies a real-time SDR→HDR luminance expansion via a custom Metal compute shader, and presents the result in a borderless EDR (Extended Dynamic Range) overlay window — making non-HDR Windows games appear with full HDR output on MacBook Pro Liquid Retina XDR displays.

## Features

- **One-click HDR** — Toggle HDR on/off from the menu bar for any windowed application
- **Zero game modification** — No hooks, no injection, no private APIs. Works with any CrossOver version, any bottle, any DirectX backend
- **XDR-optimized** — Tuned for MacBook Pro Liquid Retina XDR (1600 nit peak, P3 wide color, ~3.0–3.2x EDR headroom)
- **Multiple HDR algorithms** — Parametric Roll-off (recommended), Gamma Expansion, Reinhard Inverse, and Local Luminance
- **Sub-2ms latency** — Metal compute shader pipeline adds minimal overhead on Apple Silicon
- **Non-destructive overlay** — Original game window is never modified; EDR overlay floats on top pixel-perfect
- **Click-through** — Game remains fully interactive underneath the overlay
- **Fully configurable** — Advanced settings panel with per-parameter shader tuning

## Requirements

- macOS 13.0 Ventura or later
- Apple Silicon Mac (M1/M2/M3/M4) or Intel Mac with Metal support
- Display with EDR support (MacBook Pro XDR recommended)
- Screen capture permission (granted on first launch)

## How It Works

```
┌──────────────┐    ┌──────────────────┐    ┌──────────────────┐    ┌───────────────┐
│  Game Window  │───▶│  ScreenCaptureKit │───▶│  Metal Compute   │───▶│  EDR Overlay  │
│  (SDR output) │    │  (SCStream)       │    │  Shader (HDR)    │    │  Window       │
└──────────────┘    └──────────────────┘    └──────────────────┘    └───────────────┘
                     16-bit float RGBA        SDR→HDR expansion      CAMetalLayer with
                     ExtendedLinearDisplayP3  Luminance-preserving   wantsExtendedDynamicRange
```

1. **Capture** — ScreenCaptureKit captures the target game window at native Retina resolution in 16-bit float RGBA
2. **Process** — A Metal compute shader applies luminance-aware HDR expansion, selectively boosting highlights into EDR range while preserving shadows and midtones
3. **Present** — The processed frame is presented on a borderless overlay window with a `CAMetalLayer` configured for Extended Dynamic Range

## HDR Algorithms

| Algorithm | Best For | Performance |
|-----------|----------|-------------|
| **Parametric Roll-off** | Most games (default) | Fast |
| **Gamma Expansion** | Quick & dirty boost | Fastest |
| **Reinhard Inverse** | Games with filmic tonemapping | Fast |
| **Local Luminance** | Bright UI-heavy scenes | Expensive |

### Parametric Roll-off (Recommended)
Leaves shadows and midtones untouched. Gently lifts upper-mids, aggressively expands specular highlights and emissives into XDR headroom. Preserves hue by scaling RGB proportionally to luminance changes.

### Reinhard Inverse
Assumes the game applied Reinhard tonemapping (`y = x/(1+x)`) and reverses it before expanding. Excellent for RPGs and open-world games with filmic color grading.

### Local Luminance
Samples surrounding pixels to make context-aware expansion decisions. Avoids blowing out uniformly bright scenes like menus and loading screens. Higher GPU cost due to neighbourhood sampling.

## Building

### Prerequisites
- Xcode 15.0+
- macOS 13.0+ SDK

### Setup

1. Clone the repository:
   ```bash
   git clone https://github.com/YOUR_USERNAME/WineHDR.git
   cd WineHDR
   ```

2. Open the Xcode project:
   ```bash
   open CrossOverHDR.xcodeproj
   ```

   If the `.xcodeproj` is not yet generated, create a new macOS App project in Xcode:
   - Product name: `CrossOverHDR`
   - Interface: SwiftUI
   - Language: Swift
   - Deployment target: macOS 13.0
   - Add all source files from `CrossOverHDR/` to the project
   - Set the bridging header to `CrossOverHDR-Bridging-Header.h`
   - Add `CrossOverHDR.entitlements` to the target

3. Build and run (⌘R)

### Important Build Settings
- **Bridging Header**: `CrossOverHDR-Bridging-Header.h` (required for Metal shader types)
- **Info.plist**: Set `LSUIElement = YES` (menu bar agent, no dock icon)
- **Entitlements**: Sandbox disabled, screen capture enabled
- **Deployment Target**: macOS 13.0

## Project Structure

```
WineHDR/
├── CrossOverHDR/
│   ├── App/
│   │   ├── CrossOverHDRApp.swift          # @main entry point
│   │   ├── AppDelegate.swift              # NSApplicationDelegate, session management
│   │   └── Info.plist
│   ├── MenuBar/
│   │   ├── MenuBarController.swift        # Future: extracted menu bar logic
│   │   └── MenuBarView.swift              # SwiftUI popover with window picker
│   ├── Capture/
│   │   ├── WindowPicker.swift             # SCShareableContent wrapper
│   │   ├── CaptureSession.swift           # SCStream lifecycle + frame delivery
│   │   └── CaptureOutputHandler.swift     # Thin coordinator (reserved for v2)
│   ├── Shader/
│   │   ├── HDRShader.metal                # Metal compute shader (4 algorithms)
│   │   └── ShaderTypes.h                  # Shared Swift/Metal parameter struct
│   ├── Overlay/
│   │   ├── OverlayWindowController.swift  # Borderless EDR overlay window
│   │   ├── MetalOverlayView.swift         # CAMetalLayer with EDR configuration
│   │   ├── HDRShaderPipeline.swift        # Compute pipeline state + dispatch
│   │   └── OverlayPositionTracker.swift   # Follows source window position at 60Hz
│   ├── Settings/
│   │   ├── SettingsModel.swift            # Observable settings with UserDefaults persistence
│   │   ├── SettingsView.swift             # SwiftUI settings panel (shader, display, about)
│   │   └── SettingsWindowController.swift # NSWindowController wrapper
│   └── Utilities/
│       ├── DisplayInfo.swift              # EDR headroom query, display capabilities
│       └── WindowTracker.swift            # CGWindowList position utilities
├── CrossOverHDR.entitlements
├── CrossOverHDR-Bridging-Header.h
└── README.md
```

## Configuration

### Quick Start
1. Launch CrossOver HDR — it appears in the menu bar
2. Launch your game in CrossOver/Whisky
3. Click the menu bar icon → select the game window
4. Toggle "HDR Overlay" on

### Advanced Settings
Access via "Advanced Settings..." in the menu bar popover:

| Parameter | Default | Range | Description |
|-----------|---------|-------|-------------|
| Intensity | 0.75 | 0–1 | Master strength of HDR expansion |
| Midtones Threshold | 0.60 | 0–1 | Luminance below this is untouched |
| Highlight Threshold | 0.85 | 0–1 | Luminance above this gets max expansion |
| EDR Target Multiplier | 2.5 | 1–3.2 | Peak brightness target (× reference white) |
| Saturation Boost | 0.10 | 0–0.5 | P3 wide-color saturation for highlights |
| Shadow Detail | On | — | Slight lift of near-blacks |

## Technology Stack

| Layer | Technology |
|-------|------------|
| Language | Swift 5.10+ |
| UI | SwiftUI + AppKit hybrid |
| Capture | ScreenCaptureKit (SCStream) |
| GPU | Metal compute pipeline |
| Presentation | CAMetalLayer with EDR |
| Persistence | UserDefaults + Codable |
| Minimum OS | macOS 13.0 Ventura |

## Compatibility

Works with any windowed application, specifically tested with:
- **CrossOver** (all versions)
- **Whisky**
- **Wine** (native)
- Any macOS windowed application

## License

MIT

## Acknowledgments

Built with Apple's ScreenCaptureKit, Metal, and Extended Dynamic Range APIs.
