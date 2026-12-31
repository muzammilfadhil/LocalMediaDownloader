//! Small, allocation-light core. No network, crypto, or media runtime bundled.
use std::ffi::{c_char, CStr};

#[repr(u32)]
#[derive(Debug, PartialEq, Eq)]
pub enum Source {
    Invalid = 0,
    Direct = 1,
    YouTube = 2,
    Spotify = 3,
    TikTok = 4,
    Instagram = 5,
}

pub fn classify(value: &str) -> Source {
    let s = value.trim();
    let Some(rest) = s.strip_prefix("https://") else { return Source::Invalid };
    let authority = rest.split(['/', '?', '#']).next().unwrap_or("");
    if authority.is_empty() || authority.contains('@') || authority.contains('\\') ||
        authority.chars().any(char::is_whitespace) { return Source::Invalid }
    let host = authority.split(':').next().unwrap_or("").to_ascii_lowercase();
    let is_domain = |d: &str| host == d || host.ends_with(&format!(".{d}"));
    if is_domain("youtube.com") || is_domain("youtu.be") { Source::YouTube }
    else if is_domain("spotify.com") { Source::Spotify }
    else if is_domain("tiktok.com") { Source::TikTok }
    else if is_domain("instagram.com") { Source::Instagram }
    else { Source::Direct }
}

pub fn estimated_bytes(duration_ms: u64, bitrate_kbps: u64) -> u64 {
    // kb/s × milliseconds / 8 = bytes (decimal SI units).
    let value = (duration_ms as u128 * bitrate_kbps as u128) / 8;
    value.min(u64::MAX as u128) as u64
}

/// # Safety
/// Caller must provide a valid NUL-terminated UTF-8 string or NULL.
#[no_mangle]
pub unsafe extern "C" fn mudlo_classify(url: *const c_char) -> u32 {
    if url.is_null() { return Source::Invalid as u32 }
    match CStr::from_ptr(url).to_str() {
        Ok(s) => classify(s) as u32,
        Err(_) => Source::Invalid as u32,
    }
}

#[no_mangle]
pub extern "C" fn mudlo_estimate_bytes(duration_ms: u64, bitrate_kbps: u64) -> u64 {
    estimated_bytes(duration_ms, bitrate_kbps)
}

#[cfg(test)]
mod tests {
    use super::*;
    #[test] fn domains() {
        assert_eq!(classify("https://youtu.be/test"), Source::YouTube);
        assert_eq!(classify("https://www.youtube.com/playlist?list=x"), Source::YouTube);
        assert_eq!(classify("https://open.spotify.com/playlist/x"), Source::Spotify);
        assert_eq!(classify("https://vm.tiktok.com/a"), Source::TikTok);
        assert_eq!(classify("https://www.instagram.com/stories/highlights/1"), Source::Instagram);
        assert_eq!(classify("https://youtube.com.evil.test/video.mp4"), Source::Direct);
        assert_eq!(classify("https://youtube.com@evil.test/x"), Source::Invalid);
        assert_eq!(classify("http://example.com/x"), Source::Invalid);
    }
    #[test] fn estimates() {
        assert_eq!(estimated_bytes(240_000, 320), 9_600_000);
        assert_eq!(estimated_bytes(60_000, 0), 0);
        assert_eq!(estimated_bytes(u64::MAX, u64::MAX), u64::MAX);
    }
}
