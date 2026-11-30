# glass-music — iOS 9 port (iPad 2, armv7)

A ground-up rewrite of glass-music for a jailbroken iPad 2 on iOS 9.3.x. The
SwiftUI/Swift-concurrency codebase on `main` can't run there, so this is UIKit +
Objective-C, built with Theos on CI (no local toolchain, no Xcode) and installed
on the device as a `.deb`.

## Milestone 0 — `GlassH`
The smallest possible proof: draw "H" on the screen. If CI produces an
installable `.deb` and it opens on the iPad showing the letter, the whole chain
holds — armv7 toolchain, on-device install, UIKit rendering. Only then do we
build features on it.

The uncertain link is getting an **armv7-capable iOS SDK** onto the CI runner
(modern SDKs dropped armv7). The first build is a probe; its log tells us exactly
where that stands.

## Install on the device
```
# copy the built .deb to the iPad, then:
dpkg -i com.shehin.glassh_*.deb
# or open it in Filza and install
```

## Later layers
network+audio core (MP3 stream from Navidrome) → player engine + caching →
smart shuffle → the screens, rebuilt one at a time. Logic carries from `main`;
only the UI and the async model are truly new.
