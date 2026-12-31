<p align="center">
  <img src="docs/aura.svg" width="112" alt="Aura">
</p>

<h1 align="center">Aura for Spotify</h1>

<p align="center">
  Твик для Spotify на iOS от <a href="https://github.com/fuckmmw-afk"><strong>fuckmmw</strong></a><br>
  Интерфейс в стиле Apple Music, живые обложки и настройка звука без джейлбрейка.
</p>

<p align="center">
  <a href="https://github.com/fuckmmw-afk/aura-spotify/releases/latest/download/Aura2.dylib"><img src="https://img.shields.io/badge/Download-24292f?style=for-the-badge&amp;logo=apple&amp;logoColor=white" alt="Скачать последнюю стабильную Aura (.dylib)"></a>
  <a href="https://github.com/fuckmmw-afk/aura-spotify/actions"><img src="https://img.shields.io/badge/Actions-24292f?style=for-the-badge&amp;logo=githubactions&amp;logoColor=white" alt="Actions"></a>
  <a href="SOURCES.md"><img src="https://img.shields.io/badge/Sources-24292f?style=for-the-badge&amp;logo=github&amp;logoColor=white" alt="Исходники"></a>
  <a href="https://github.com/fuckmmw-afk/aura-spotify/issues"><img src="https://img.shields.io/badge/Issues-24292f?style=for-the-badge&amp;logo=github&amp;logoColor=white" alt="Обсуждение"></a>
</p>

<p align="center">
  <img src="docs/gallery/lyrics.gif" width="31%" alt="Печатная машинка — текст появляется по буквам">
  <img src="docs/gallery/words.gif" width="31%" alt="Текст песни по одному слову">
  <img src="docs/gallery/radik.gif" width="31%" alt="Живая обложка Wassup — Radik">
</p>

<p align="center"><strong>Интерфейс Spotify</strong></p>

<p align="center">
  <img src="docs/gallery/home.webp" width="31%" alt="Главная">
  <img src="docs/gallery/library.webp" width="31%" alt="Медиатека">
  <img src="docs/gallery/search.webp" width="31%" alt="Поиск">
</p>

<p align="center">
  <a href="https://github.com/fuckmmw-afk/aura-spotify/releases">Все релизы</a> ·
  <a href="https://fuckmmw.space/repo/source.json">Каталог твиков</a> ·
  <a href="#build-it">Сборка</a> ·
  <a href="NOTICE">Авторство</a>
</p>

## Возможности Aura

- **Плеер** подбирает цвета под обложку альбома и подсвечивает слова в такт музыке.
- **Живые обложки** используют модели, которые обрабатывают изображение прямо на iPhone.
- **SoundCloud** позволяет искать и слушать треки внутри Spotify.
- **JamesDSP** добавляет эквалайзер и звуковые эффекты.

## License & Attribution

[Aura for Spotify](https://github.com/fuckmmw-afk/aura-spotify) © 2026 **fuckmmw** · [GNU GPL v3](LICENSE)

When distributing Aura or a fork, preserve the author and original source
link as specified in [NOTICE](NOTICE) under GPL §7(b). Provide the corresponding
source for binaries under GPL §6.

[Authors and redistribution](COPYRIGHT.md) · [Source by version](SOURCES.md)

## Build it

No IPA is distributed. Bring a decrypted **Spotify 9.1.78**, **9.1.88**, **9.1.90**, **9.2.0**, **9.2.2**, **9.2.4** or **9.2.6** IPA; you get an unsigned
`vitrine-<mod version>.ipa` to sign with SideStore, Feather or any certificate signer. Releases have no `.deb`:
injected by hand, the tweak alone misses the app changes the redesign needs (its glass tab bar), the Live
Activity, Music Haptics in the background and Connect's local discovery, so build the IPA instead.

### Build with GitHub Actions

Fork the repo, enable Actions, run **Build IPA from your own Spotify IPA**. It takes a direct link to
your decrypted `.ipa` and hands the built IPA back as a workflow artifact. No Mac needed; the link is
masked in the log and the result stays in your fork.

To build in [Pixie](docs/pixie.md), the download manager, tick **Build in Pixie** before you press
**Run workflow**. The workflow runs on one of GitHub's macOS machines, so you still need no Mac.

### Build on a Mac

Theos in `~/theos` and Xcode with an iPhoneOS 26+ SDK (`xcode-select` it). An SDK in `~/theos/sdks`
alone builds too, but without the Live Activity. Then:

    brew install make ldid dpkg zsign libimobiledevice
    uv tool install "cyan @ git+https://github.com/asdfzxcvbn/pyzule-rw"

Put the decrypted `.ipa` in `ipa/`, then:

    make release    # out/vitrine-<version>.ipa, ready to sign
    make install    # the same, signed with your certificate and installed over USB or Wi-Fi

Add `PIXIE=1` to either one to build in Pixie: `make release PIXIE=1`.

`scripts/pipeline.sh <ipa> --no-flex --keep-watch` keeps Spotify's Apple Watch app (**untested**). Only its
arm64 build survives decryption on an iPhone, so it can run only on an Apple Watch Series 9, Ultra 2 or newer, and
it needs a signer that renames the Watch app to your App ID and signs it with a profile of its own that includes the
Watch. `make install` does not do that yet.

`make install` reads `SIGN_P12`, `SIGN_PROFILE` and `SIGN_P12_PASSWORD` from `.signing.env`; copy
`.signing.env.example` and fill it in.

The first build spends a minute reading Spotify's flags out of your IPA. `make flags` regenerates it.

### Install from Linux or Windows with xtool (**untested**)

The build needs Xcode, so it can't run on Linux or Windows. Build the IPA with GitHub Actions instead (see
**Build with GitHub Actions**), download the workflow artifact and unzip it to get `vitrine-<version>.ipa`. Then
sign and install it with [xtool](https://xtool.sh), which runs on Linux and on Windows through WSL.

Set up xtool by its [Linux guide](https://github.com/xtool-org/xtool/blob/main/Documentation/xtool.docc/Installation-Linux.md):
Swift, `usbmuxd` and the xtool AppImage. Then run `xtool auth` to log in with your Apple ID. Skip the guide's
`Xcode.xip` step: it is only for building apps. On WSL, pass the iPhone's USB through with
[usbipd-win](https://github.com/dorssel/usbipd-win). Plug in the iPhone, trust the computer, then run:

    xtool install vitrine-<version>.ipa

Before the first launch, turn on Developer Mode (Settings → Privacy & Security; the switch appears after the
install) and trust your Apple ID under Settings → General → VPN & Device Management. With a free Apple ID the app
expires after 7 days; run `xtool install` again. A free Apple ID also allows only one App Group, so xtool may refuse
the IPA, or the Live Activity and widgets may stop updating. A paid Apple Developer Program account avoids both
limits. Tell us how it went in [the issues](https://github.com/fuckmmw-afk/aura-spotify/issues).

### Signing

Sign with a bundle id matching your certificate's App ID. If it doesn't match, the app still works
but tapping the player on the lock screen won't open it — and it tells you on first launch which id
to use. In Feather, copy the App ID into **Identifier** and leave **PPQ protection** off; AltStore,
SideStore and Sideloadly get this right on their own.

The app keeps Spotify's bundle id, so it installs over the real Spotify.

## Credits

Aura is based on [Vitrine](https://github.com/My-Name-Is-Jeff/vitrine) by My-Name-Is-Jeff and contributors.
Vitrine is a fork of [spoti.pw](https://github.com/skopevoj/spoti.pw) by Vojtěch Škopek, taken from
0.21.1 (commit `c790445`, 2026-09-23), the last version released under GPL-3.0, and modified since.

- SoundCloud search and playback (`tweak/Sources/SpotCloud`): the mod's own code, once the separate SpotCloud tweak. Not affiliated with SoundCloud.
- AI effects (`tweak/Sources/Aura`): Aura's own code, once a separate add-on. Models, downloaded at run time: Depth Anything V2 Small (Apache-2.0), Real-ESRGAN general-x4v3 (BSD-3-Clause), Big-LaMa (Apache-2.0), MI-GAN (MIT), SAM 2.1 (Apache-2.0). Typeface: Gagalin © Iordanis Passas.

[cyan](https://github.com/asdfzxcvbn/pyzule-rw) injects, [Theos](https://theos.dev) builds, and
[FLEX](https://github.com/FLEXTool/FLEX), as hopeless's AutoFLEX build in `vendor/`, is the inspector
the view trees are read through. The ad blocking, the Premium state, and SponsorBlock are ported from
[EeveeSpotify Reincarnated](https://github.com/SideloadLabs/EeveeSpotifyReincarnated).

GPL-3.0. Not affiliated with Spotify.
