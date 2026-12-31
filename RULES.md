# Engineering rules

1. Do not embed secrets, platform credentials, cookies, provisioning profiles or signing keys.
2. Validate URLs and response types; never retrieve protected music or bypass access control.
3. Save files to disk, not entire media into RAM; bound concurrency and collection size.
4. Never imply unavailable quality is supported; mark uncertain sizes honestly.
5. Preserve user-selectable organized folders; sanitize paths; avoid accidental overwrites.
6. Do not persist temporary previews in Documents.
7. Do not claim a build, install, or real-device test passed without evidence.
8. Keep code signing explicit; an unsigned IPA needs valid signing for installation.
9. Treat desktop tool exports as metadata. Create a download variant only from an explicit app manifest or an authorized direct-file URL.
10. Use the shared direct media response checks for preview and queue completion. Reject known platform delivery hosts and HLS/DASH playlists.
