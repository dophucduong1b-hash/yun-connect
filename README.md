# YunConnect

**Author:** Yunzy  
**Version:** 3.0.0

YunConnect is a cross-platform local network file and message sharing app built by **Yunzy**, combining full protocol v2.1 LAN transfer capabilities (Rust core + Flutter) with the clean, flat **YunzyShare** interface across Mobile, Tablet, and Desktop.

## Features

- **Zero-Cloud LAN Transfers**: Share files, folders, text snippets, and clipboard items over local Wi-Fi/Ethernet via HTTPS (TLS self-signed) or HTTP on port `53317`.
- **Orbital Radar & Discovery**: Automatic UDP multicast + subnet scanning, manual IP dialing, hashtag quick-connect, and favorites management.
- **Web Share (Receive & Send via Link)**: Share files to browsers or receive uploads from any browser via a local web link and QR code.
- **Complete Transfer Controls**: Quick Save (Off / Favorites / On), PIN protection, multiple/single send modes, receive history, checksum verification, and desktop system tray support.
- **YunzyShare UI**: Crisp flat Light & Dark surfaces (`#1F6FEB` / `#4D94FF`), zero gradients, floating 3-tab dock, and responsive layouts for Mobile, Tablet, and Desktop.

## Building from Source

Requirements:
- Flutter SDK (`^3.41.0`) & Dart SDK (`^3.11.0`)
- Rust toolchain (`cargo` & `rustc`)

```bash
cd app && flutter pub get
cd ../packages/localsend_isolates/rust_builder/cargokit/build_tool && flutter pub get
cd ../../../../../app

# Run or build
flutter build macos --release
flutter build apk --release
flutter build windows --release
```

## License

Licensed under the Apache License, Version 2.0. See [LICENSE](LICENSE) for details.
