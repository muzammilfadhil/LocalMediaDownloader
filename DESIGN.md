# Design

## Architecture
SwiftUI views → native URLSession / AVFoundation → Rust C ABI core.
Rust is compiled as an ARM64 static library, without external crates. FFI uses scalar values and caller-owned UTF-8 only, avoiding a runtime dependency. Swift owns iOS-specific lifecycle, networking, file permissions, and media frameworks. This is intentionally not a claim that all logic is Rust; native services avoid duplicating runtimes and integrate background transfers.

## Model
MediaCollection → MediaItem → MediaVariant.
Variants include label, authorized HTTPS URL, file extension, optional content size, bitrate and resolution, audio flag, and optional preview flag.
Source variants are not synthesized from platform URLs. Direct files use HEAD when available. Use supplied size or Rust bitrate estimate. When unknown, do not invent bytes. Preview variants are never included in permanent queue.

`MetadataImport` reads up to 4 MB from the security-scoped file selected in Files. Tool exports are decoded into the same collection model with empty variant lists. Only the app manifest schema supplies downloadable variants. Metadata adapters extract supported titles, authors, durations and source pages, and ignore candidate media URLs, artwork, cookies and headers in exports. Rust classifies known platform pages and delivery hosts. The Swift provider applies the same HTTP response and file policy to HEAD, temporary preview and background download completion. Progressive direct files use URLSession. HLS/DASH manifests get an unsupported-format message.

## Storage
Documents stores actual media and user folders. Application Support stores atomic JSON queue records and optional URLSession resume data. Temporary preview directory is cleaned at launch and after playback. User selects default directory, collection folder, or custom relative path. Folder names sanitized and traversal components discarded. Existing files receive suffixes instead of overwrite. External folder copy uses security-scoped access granted via Files picker. No backend or telemetry.

## Queue
States: queued → downloading → finished; paused, failed and canceled can be retried. Background URLSession transfers have two app-level active download slots. Files are streamed to disk, moved from URLSession temporary locations, then placed in chosen folder. Resume depends on origin and system; if resume data fails the user can cancel and retry from the beginning. Jobs and history persisted. Progress is transient during transport; actual completion and status saved.
iOS background execution and force-quit behavior are OS controlled; arbitrary continuous transcoding in background is not promised.

## Sources
- Direct HTTPS: authorized media only.
- YouTube and Spotify: official metadata API where the user has access; no protected audio/video retrieval.
- Spotify playlists accept `items` and legacy `tracks` response shapes. If the playlist metadata omits its items page, use Spotify's official `/playlists/{id}/items` endpoint with the session token. Follow pages within the verified collection path.
- TikTok and Instagram: source link; separately support own downloaded files and authorized manifest.
- yt-dlp, spotDL, Instaloader and tiktok-api-dl: metadata file compatibility without running the original tool or shipping its runtime. Instaloader supports uncompressed post JSON. TikTok supports video and collection exports with an identifiable author and video ID.
- No secrets in repo. API credentials entered per session, not persisted.
- Native AVFoundation handles compatible video and audio conversion; optional future format encoders must be assessed for size, license and battery.
