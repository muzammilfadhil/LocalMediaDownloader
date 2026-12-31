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
- Per-item quality/format selection, total estimated size, selective batch queue.
- Low-resolution temporary preview if an explicit preview or low variant is supplied.
- App-owned background download queue, pause/resume where origin and iOS support it, retry, cancel, persisted history.
- Native local conversion presets (compatible video to MP4; extract/imported audio to M4A).
- Custom/default/collection folders, browse, move, delete, export/share/copy to a folder selected from Files.
- YouTube Data API metadata for video/playlist with a user-provided API key.
- Spotify Web API metadata for track, album and playlist with an authorized access token, access depending on account, token scopes and current API restrictions.
- TikTok and Instagram link identification, open original link, import authorized file or manifest.

## Platform limitations (important)

This is a functional local media-manager codebase, **not a bypass/downloader for arbitrary YouTube, Spotify, TikTok or Instagram URLs**. Platform APIs do not grant downloadable media for all URLs. YouTube and Spotify are metadata-only here; Instagram/TikTok pages open in the source service. No private-story or highlight scraping, DRM bypass, stream ripping, or downloading protected music. For authorized multi-item story/highlight/reel/playlist downloads, supply your own direct media references in a JSON manifest, or import the files you have permission to use.

Quality choices reflect supplied source variants. A lone direct link has only Original. Native conversions operate after authorized media is saved; no bundled MP3 or FLAC encoder, no guaranteed actual bitrate for the native Apple export presets. Estimates are approximate unless a content length is supplied; a preview requires a genuine low-resolution variant rather than pretending a higher-quality fetch is low-resolution.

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
bash scripts/build-ipa.sh
```

## Verification

CI runs Rust unit tests before building the ARM64 app. This repository was generated in a Linux workspace without an installed Rust toolchain or Apple SDK; an actual iOS compile, install, and device test must be run in GitHub Actions/on-device. See `docs/TESTING.md`.

## References

- Rust iOS: https://doc.rust-lang.org/rustc/platform-support/apple-ios.html
- Background transfer: https://developer.apple.com/documentation/foundation/downloading-files-in-the-background
- Apple distribution: https://developer.apple.com/documentation/xcode/distributing-your-app-for-beta-testing-and-releases
- YouTube policy: https://developers.google.com/youtube/terms/developer-policies
- Spotify developer policy: https://developer.spotify.com/policy
- TikTok display API: https://developers.tiktok.com/docs/en/display-api-get-started/

## License

No publication license has been selected. Choose an appropriate license before distributing or inviting third-party contributions.
