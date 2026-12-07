# Implementation references

The source is an independent Swift implementation with no external runtime dependencies. These references were used to verify platform behavior and local wire protocols.

- [Apple: MenuBarExtra](https://developer.apple.com/documentation/swiftui/menubarextra) — window-style menu bar utility and `LSUIElement`.
- [Apple: Applying Liquid Glass](https://developer.apple.com/documentation/SwiftUI/Applying-Liquid-Glass-to-custom-views) — system materials and native glass controls.
- [Apple: Local Network privacy](https://developer.apple.com/documentation/technotes/tn3179-understanding-local-network-privacy) — usage description, stable signing identity, macOS multicast entitlement distinction.
- [Apple: NSAllowsLocalNetworking](https://developer.apple.com/documentation/bundleresources/information-property-list/nsapptransportsecurity/nsallowslocalnetworking) and [ATS domain exceptions](https://developer.apple.com/documentation/bundleresources/information-property-list/nsapptransportsecurity/nsexceptiondomains) — local HTTP and IPv4 CIDR exceptions on modern macOS.
- [Sonos: Volume concepts](https://docs.sonos.com/docs/volume) — coordinator routing and preserving proportional group levels. Roomtone uses local SOAP, not this cloud API.
- [Local Sonos AVTransport reference](https://sonos.svrooij.io/services/av-transport) — playback actions, grouping URI, standalone groups, coordinator delegation.
- [Local Sonos RenderingControl reference](https://sonos.svrooij.io/services/rendering-control) — individual volume, equaliser, loudness, and optional theater EQ types.
- [Local Sonos GroupRenderingControl reference](https://sonos.svrooij.io/services/group-rendering-control) — snapshot, group volume, and group mute.
- [Local Sonos DeviceProperties reference](https://sonos.svrooij.io/services/device-properties) — household identification and service paths.
- [SoCo source](https://github.com/SoCo/SoCo/blob/master/soco/core.py) — cross-check of grouping behavior and model-specific audio controls.

Sonos local UPnP behavior is not a guaranteed public compatibility contract. Capability probing, explicit error reporting, topology reconciliation, and fallback polling account for that limitation. Real speaker/firmware combinations still need the checks in `Verification.md`.
