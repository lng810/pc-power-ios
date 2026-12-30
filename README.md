# PC Power (iOS)

Native SwiftUI companion app for the Raspberry Pi Wake-on-LAN & Remote Power relay (`https://wake.lng810.com`).

## Features
- Option 2 + 3 blend Tactical Hardware UI (large power state hero + full 5-row telemetry + bottom thumb zone)
- Ultra-minimal iOS 18+ themeable app icon (**Light**, **Dark**, and **Tinted**)
- Keychain-backed device pairing (zero hardcoded secrets)
- Single-tap **Lock** and **Sleep**; 3-second two-tap confirmation on **Reboot** and **Shutdown**
- Pulsing amber transition status badge and pending log dot with smooth 1 Hz elapsed ticker
- Native iOS haptics and automatic foreground refresh

## Auto-Updating AltStore / SideStore Source
Add this source URL in AltStore, SideStore, Feather, or any AltStore-compatible signer:

```
https://raw.githubusercontent.com/lng810/pc-power-ios/main/apps.json
```

Every push to `main` automatically builds a new versioned unsigned `.ipa`, publishes a GitHub Release (`v1.0.<run_number>`), and updates `apps.json`.

## First Launch
1. Open **PC Power**.
2. Keep the relay URL `https://wake.lng810.com`.
3. Paste your master device pairing token and tap **Pair Device**.
