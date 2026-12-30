# PC Power (iOS)

Native SwiftUI companion app for the Raspberry Pi Wake-on-LAN & Remote Power relay (`https://wake.lng810.com`).

## Features
- Tactical Hardware Utility UI matching `UI_DESIGN_SYSTEM.md`
- Keychain-backed device pairing (zero hardcoded secrets)
- Live ICMP status, latency, RDP port `3389` readiness, and last action telemetry
- **Wake My PC** primary action (auto-disabled when online)
- **Lock**, **Sleep**, **Reboot**, and **Shutdown** mechanical tiles with 3-second two-tap arming on Sleep/Reboot/Shutdown
- Native iOS haptics and smooth 1 Hz transition polling
- Built automatically as an unsigned `.ipa` via GitHub Actions (`macos-latest` + `xcodegen`)

## Getting the IPA
1. Go to the **Actions** tab on GitHub.
2. Open the latest **Build Unsigned iOS IPA** run.
3. Download the `PCPower-unsigned-ipa` artifact and unzip `PCPower-unsigned.ipa`.
4. Sign it with your certificate and install on your iPhone.
5. On first launch, enter your relay URL (`https://wake.lng810.com`) and device pairing token.
