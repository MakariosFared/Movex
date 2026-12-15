<p align="center">
  <img src="./assets/linkedin_banner.png" alt="Movex — Fast Local Transfer for Android & Windows" width="100%" />
</p>

# Movex

Fast, open-source, cross-platform local data transfer across **Android, Windows, iOS, macOS, Linux**, and any browser via a **Zero-Install Web Portal**.

> 🌐 **[Try the Interactive Web Showcase & Simulator](https://makariosfared.github.io/Movex/)** · 📥 **[Download Latest Release](https://github.com/MakariosFared/Movex/releases/latest)**

No cables, no internet required, no file-size limits, and no account sign-in.

---

## Download

Grab the latest pre-built binaries from the **[GitHub Releases](../../releases/latest)** page:

| Platform | File | Notes |
| --- | --- | --- |
| **Android (Modern 64-bit)** | `Movex-v1.0.2-Android-arm64.apk` | Recommended for almost all Android phones (smallest size) |
| **Android (Universal)** | `Movex-v1.0.2-Android-universal.apk` | Works on all Android CPU architectures |
| **Windows (64-bit)** | `Movex-v1.0.2-Windows-x64.zip` | Extract and run `movex.exe` (allow Private Network in Windows Firewall) |

> **Security Note:** Because Movex is an independent open-source app not yet signed with a paid Microsoft/Play Store certificate, Windows SmartScreen or Android may show an "Unknown source / publisher" prompt on first install. You can inspect the full source code in this repository or build it yourself below.

---

## Key Features

- **Turbo Transfer Engine:** Parallel 4-stream HTTP Keep-Alive chunked transfers with adaptive `1 MB / 4 MB / 8 MB` chunk sizes, zero-copy `Uint8List` disk I/O, and automatic checkpoint recovery (`Pause` / `Resume`) if Wi-Fi drops.
- **Zero-Install Web Portal:** Share a QR code or local URL (with optional 4-digit PIN) so any laptop or phone can upload, download, browse gallery photos, and pull APKs directly from a browser—no app installation required.
- **Smart App & Split-APK Manager (Android):** Browse installed apps, automatically bundle Split APKs into installable `.apks` archives, pull APKs to your PC, or push `.apk` / `.apks` files to Android devices.
- **Gallery Pull + Smart Compress:** Preview device photos remotely and pull them in **Original**, **Balanced** (max 1920px, JPEG Q82), or **Compact** (max 1280px, JPEG Q68) mode.
- **Trusted Devices & Smart Inbox:** Mark your own devices as Trusted for instant auto-acceptance, and automatically organize received files into folders (`Pictures`, `Videos`, `APKs`, `Documents`, `Audio`, `Archives`, `Other`) with Android MediaStore gallery export.
- **Background Foreground Service (Android):** Keeps large transfers alive with live progress notifications even when the screen turns off.
- **Bilingual AR / EN & Adaptive UI:** Full Arabic RTL and English LTR support with OLED Carbon Dark and Crisp Paper Light themes across a clean 4-tab interface (`Send`, `Web Portal`, `Library`, `Inbox`).

---

## Architecture

```text
[ Adaptive Flutter UI (Send · Web Portal · Library · Inbox) ]
                              │
                 [ BLoC / Cubit State Layer ]
                              │
      ┌───────────────────────┼───────────────────────┐
      ▼                       ▼                       ▼
[ UDP Discovery ]    [ Turbo Transfer Engine ]  [ Feature Services ]
  Broadcast            LanHttpTransport (4x)      SmartInboxRouter
  Port 45845           MovexLocalServer           ImageCompressor (Isolate)
                       (HTTP + WebSocket)         ApkManager / ApkPacker
                                                  BackgroundTransferService
```

See [PROTOCOL.md](PROTOCOL.md) for the Movex Local Protocol v1 specification.

---

## Build from Source

```bash
git clone https://github.com/MakariosFared/Movex.git
cd Movex
flutter pub get
flutter run
```

### Release Build Commands

```bash
# Android (Split per ABI - recommended)
flutter build apk --release --split-per-abi

# Android (Universal)
flutter build apk --release

# Windows Desktop
flutter build windows --release
```

---

## Contributing

Contributions, bug reports, and feature requests are welcome! Please open an issue or submit a pull request. Read [PROTOCOL.md](PROTOCOL.md) before modifying wire formats.

## License

Licensed under the [MIT License](LICENSE).
