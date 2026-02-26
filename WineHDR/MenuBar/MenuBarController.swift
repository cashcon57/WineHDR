import AppKit

/// MenuBarController manages the NSStatusItem lifecycle.
/// In v1, this logic lives directly in AppDelegate. This file exists
/// as a future extraction point for multi-window or multi-profile support.
///
/// The status item setup, popover management, and icon state toggling
/// are currently handled by AppDelegate.swift.
