# Acceptance checklist

- Cargo unit tests: source-domain routing, malicious authority, byte estimates and saturation.
- macOS Actions: XcodeGen, Rust static linkage, release ARM64 build and archive integrity.
- Device: sign, install, launch, check iOS Files visibility.
- Use an authorized HTTPS MP4/audio file; check HEAD estimate (or Unknown); queue to default folder; inspect resulting file.
- Import example manifest after replacing the example.invalid URLs with your own authorized media endpoints. Select all, choose qualities separately, save in a collection folder; verify no preview entries are queued.
- Test custom Music/Albums folder, duplicate filename suffix, move and copy to an external user-selected folder, delete.
- Pause and resume a large authorized file; test server without resume support, cancel, retry, lock device, switch apps, reconnect on launch.
- Try a low-quality preview; verify it disappears from temp directory after closing. No low variant: preview action not shown.
- Import an own video from Files; test compatible native video export and M4A audio extraction.
- Metadata API tests with your own authorized YouTube API key and Spotify access token; expired token should report error. Confirm platform results do not offer protected-media download.
- Inspect memory/energy using Xcode Instruments on real hardware; no measured resource claims yet.
