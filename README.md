# Local Media Downloader - Mudil

A local-first native iOS media manager for authorized direct media and user-owned files.

| Property | Value |
|---|---|
| Repository | `mudlocodownloader-rust` |
| Display name | Local Media Downloader - Mudil |
| Bundle ID | `me.mudil.medialocaldownloader` |
| Artifact | `LocalDownloaderMudil.ipa` |
| Author | Muzammil Fadhil (Mudil) |
| Target | iOS/iPadOS 16+, ARM64 |
| Engine | Rust static library + SwiftUI / Apple native APIs |

## Upload ke GitHub (Windows OK)

Extract ZIP. The repository root contains this README, `project.yml`, `core/`, `ios/`, `scripts/` and hidden `.github/`.

1. Create an empty GitHub repository named `mudlocodownloader-rust`.
2. Open CMD/PowerShell at the extracted repository root. Do not create a second nested repository folder.
3. Run:

```powershell
git init
git add .
git commit -m "Initial Local Media Downloader"
git branch -M main
git remote add origin https://github.com/muzammilfadhil/mudlocodownloader-rust.git
git push -u origin main
```

Change the URL if your GitHub username is different. Alternatively upload all files and folders via GitHub, ensuring the hidden `.github/workflows/build-ios.yml` is included.

4. Open **Actions → Build iOS IPA**. A push to main runs the workflow; manual runs are also supported.
5. After green completion, download artifact **LocalDownloaderMudil** and extract the artifact ZIP. Inside is `LocalDownloaderMudil.ipa`.
6. Optional release: `git tag v0.1.0` then `git push origin v0.1.0`. A GitHub Release is created with the IPA.

**Important:** the artifact is unsigned. It is not directly installable without valid signing/provisioning. Use a signing workflow authorized for your own device (for example your own Apple development identity and Xcode, or a compatible sideloading tool). This CI does not require an Apple signing secret and does not bypass iOS code signing. For signed distribution, configure a proper Apple Developer certificate/profile and archive/export in Xcode; never commit credentials.

## What works in this source

- Authorized direct HTTPS media links (audio/video/images).
- Import media files through Files; import JSON collections with explicitly supplied downloadable variants.
- Per-item format, resolution and bitrate selection from supplied variants, total estimated size, selective batch queue.
- Low-resolution temporary preview if an explicit preview or low variant is supplied.
- App-owned background download queue, pause/resume where origin and iOS support it, retry, cancel, persisted history.
- Native local conversion presets (compatible video to MP4; extract/imported audio to M4A).
- Custom/default/collection folders, browse, move, delete, export/share/copy to a folder selected from Files.
- YouTube Data API metadata for video/playlist with a user-provided API key.
- Spotify Web API metadata for track, album and playlist with an authorized access token, access depending on account, token scopes and current API restrictions.
- TikTok and Instagram link identification, open original link, import authorized file or manifest.
- Offline metadata import from supported yt-dlp, spotDL, Instaloader and tiktok-api-dl exports. Use **Import media or collection** in the Download tab.

## Compatibility with desktop tools

Upstream versions checked on 2026-12-31. The app reads these files from Files and displays their collection, title, author and duration when available. An authorized manifest supplies any downloadable variants separately.

| Tool | Local metadata accepted | Native iOS equivalent |
|---|---|---|
| [yt-dlp 2026.12.12](https://github.com/yt-dlp/yt-dlp/releases/tag/2026.12.12) | Single-item or flat playlist `.info.json`, using the title, author, duration and recognized YouTube page links | Explicit file variants, size estimates, URLSession queue, AVFoundation export |
| [spotDL v4.6.0](https://github.com/spotDL/spotify-downloader/releases/tag/v4.6.0) | Saved `.spotdl` or `.json` song array with Spotify track IDs | Spotify Web API metadata and offline saved collections |
| [Instaloader v4.16.2](https://github.com/instaloader/instaloader/releases/tag/v4.16.2) | Uncompressed `Post` JSON with the `instaloader` and `node` fields | Instagram post link and authorized Files import |
| [tiktok-api-dl 1.4.0](https://github.com/TobyG74/tiktok-api-dl/blob/master/package.json) | JSON video metadata with an ID and author username, or playlist/collection JSON with `itemList`, wrapped or raw | TikTok source links and offline collections |

yt-dlp and spotDL depend on Python and use additional tooling for extraction or post-processing. Instaloader relies on Instagram access patterns and Python, and tiktok-api-dl includes Node and Playwright plus unofficial providers. The iOS build uses no extractor, package runtime or download proxy. For compatible local files, AVFoundation covers the app's MP4 and M4A presets. FFmpeg would expand codec coverage and add binary size, licensing review and encoding tests, so it is outside the current preset scope. [yt-dlp dependencies](https://github.com/yt-dlp/yt-dlp/tree/2026.12.12#dependencies) · [spotDL setup](https://github.com/spotDL/spotify-downloader/tree/v4.6.0) · [Instaloader](https://instaloader.github.io/) · [tiktok-api-dl API](https://github.com/TobyG74/tiktok-api-dl/blob/master/docs/en/api.md) · [FFmpeg licensing](https://ffmpeg.org/legal.html)

## Platform limitations (important)

This is a functional local media-manager codebase, **not a bypass/downloader for arbitrary YouTube, Spotify, TikTok or Instagram URLs**. Platform APIs do not grant downloadable media for all URLs. YouTube and Spotify are metadata-only here; Instagram/TikTok pages open in the source service. No private-story or highlight scraping, DRM bypass, stream ripping, or downloading protected music. For authorized multi-item story/highlight/reel/playlist downloads, supply your own direct media references in a JSON manifest, or import the files you have permission to use.

Quality choices reflect supplied source variants. A lone direct link has only Original. Native conversions operate after authorized media is saved. The Apple presets choose the output bitrate and support compatible MP4 and M4A exports. Estimates are approximate unless a content length is supplied. A temporary preview needs an explicit preview or a low-resolution or low-bitrate variant. Direct transfers require complete files. HLS/DASH playlist URLs and recognized platform delivery hosts are unsupported.

## Storage

Files are stored in the app's Documents directory, exposed in iOS Files under On My iPhone. Configure the default path in Settings, e.g. Downloads, Music/Albums or Video. When queuing, choose Default folder, One folder per collection, or Custom folder. Example:

```text
Documents/
  Downloads/
    My Authorized Playlist/
      My own recording.mp4
      My second recording.mp4
  Music/
    Albums/
  Video/
    Reels/
```

Choose Files → New folder to create folders; use a file's menu to move, convert, delete, share, or copy to a picked external provider folder. External folders require user permission and are copied after the download finishes; background transfers target app-owned Documents to avoid expired external security scopes. Cannot write arbitrary iOS system folders.

## Local macOS build

Install Xcode, Xcode command-line tools, Rust stable via rustup and XcodeGen via Homebrew. Then:
```bash
cargo test --locked --manifest-path core/Cargo.toml
bash scripts/test-metadata.sh
bash scripts/build-ipa.sh
```

## Verification

GitHub Actions runs Rust unit tests, then uses `macos-26-intel` with Node.js 26 to test the Swift–Rust integration and compile the ARM64 iOS app. The workflow uploads the unsigned `LocalDownloaderMudil.ipa`. Follow `docs/TESTING.md` for device verification after signing.

## References

- Rust iOS: https://doc.rust-lang.org/rustc/platform-support/apple-ios.html
- Background transfer: https://developer.apple.com/documentation/foundation/downloading-files-in-the-background
- Apple distribution: https://developer.apple.com/documentation/xcode/distributing-your-app-for-beta-testing-and-releases
- YouTube policy: https://developers.google.com/youtube/terms/developer-policies
- Spotify developer policy: https://developer.spotify.com/policy
- TikTok display API: https://developers.tiktok.com/docs/en/display-api-get-started/

## License

No publication license has been selected. Choose an appropriate license before distributing or inviting third-party contributions.
