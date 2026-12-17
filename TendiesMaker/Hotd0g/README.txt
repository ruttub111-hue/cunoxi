hotd0g — sandbox escape for iOS 15.0–27.3 (RC)
Copyright (C) 2026 Simon Münch (lostfnm)
Source: https://github.com/lostfnm/hotd0g
License: GNU General Public License v3.0 (see the header of Hotd0gShim.m)

Files in this folder are taken from poc/hotd0g/Hotd0gShim.m and adapted for
TendiesMaker:

- sandbox_extension_consume / sandbox_extension_release are resolved at runtime
  with dlsym instead of being linked directly, so the same object builds for the
  Simulator SDK used by CI and for the device SDK.
- Added write primitives that the original read-only shim did not have:
  hd_mkdir, hd_write, hd_delete, and hd_open_posterboard.

The exploit itself is unchanged. TendiesMaker uses it to reach the PosterBoard
data store and write a still-image wallpaper descriptor (see
TendiesMaker/Utils/Hotd0gBridge.swift and PasscodePosterBuilder.swift).
