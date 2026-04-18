use std::ffi::c_void;

use base64::engine::general_purpose::STANDARD as BASE64;
use base64::Engine;
use chrono::{DateTime, Utc};
use ed25519_dalek::{Signature, VerifyingKey, PUBLIC_KEY_LENGTH, SIGNATURE_LENGTH};
use serde::{Deserialize, Serialize};

/// Ed25519 public key for license verification (base64-encoded).
/// Replace this with your actual public key after generating a keypair.
const PUBLIC_KEY_B64: &str = "REPLACE_WITH_YOUR_ED25519_PUBLIC_KEY_BASE64";

/// Sentinel used to detect an unreplaced placeholder at runtime. Must stay in
/// sync with the literal above.
const PUBLIC_KEY_PLACEHOLDER: &str = "REPLACE_WITH_YOUR_ED25519_PUBLIC_KEY_BASE64";

/// Log a loud warning if the Ed25519 public key wasn't replaced at build time.
/// Called once from `MonitorHandle::new`. License verification will fail for
/// every key in this state — making the degraded mode discoverable rather than
/// silently handing out "invalid license key signature" errors to users.
pub fn warn_if_placeholder_public_key() {
    if PUBLIC_KEY_B64 == PUBLIC_KEY_PLACEHOLDER {
        tracing::error!(
            "license public key is the build-time placeholder; \
             license activation will reject all keys"
        );
    }
}

/// Trial duration in days.
const TRIAL_DAYS: i64 = 14;

/// UserDefaults key for first launch timestamp.
const FIRST_LAUNCH_KEY: &str = "sentrywall_first_launch";

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct LicenseInfo {
    pub email: String,
    pub created: String,
    pub valid: bool,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct LicenseStatus {
    pub state: String, // "licensed", "trial", "expired"
    pub trial_days_remaining: i64,
    pub email: Option<String>,
}

/// Validate a license key string.
///
/// License format: base64(payload) + "." + base64(signature)
/// Payload is JSON: { "email": "...", "created": "..." }
pub fn validate_license_key(key: &str) -> Result<LicenseInfo, String> {
    let parts: Vec<&str> = key.split('.').collect();
    if parts.len() != 2 {
        return Err("Invalid license key format".into());
    }

    let payload_bytes = BASE64
        .decode(parts[0])
        .map_err(|_| "Invalid license key encoding")?;
    let sig_bytes = BASE64
        .decode(parts[1])
        .map_err(|_| "Invalid signature encoding")?;

    // Verify Ed25519 signature
    let pub_key_bytes = BASE64
        .decode(PUBLIC_KEY_B64)
        .map_err(|_| "Invalid public key configuration")?;

    if pub_key_bytes.len() != PUBLIC_KEY_LENGTH {
        return Err("Invalid public key length".into());
    }

    let mut key_bytes = [0u8; PUBLIC_KEY_LENGTH];
    key_bytes.copy_from_slice(&pub_key_bytes);
    let verifying_key = VerifyingKey::from_bytes(&key_bytes).map_err(|_| "Invalid public key")?;

    if sig_bytes.len() != SIGNATURE_LENGTH {
        return Err("Invalid signature length".into());
    }
    let mut sig_array = [0u8; SIGNATURE_LENGTH];
    sig_array.copy_from_slice(&sig_bytes);
    let signature = Signature::from_bytes(&sig_array);

    verifying_key
        .verify_strict(&payload_bytes, &signature)
        .map_err(|_| "Invalid license key signature")?;

    // Parse payload
    let info: LicenseInfo =
        serde_json::from_slice(&payload_bytes).map_err(|e| format!("Invalid payload: {}", e))?;

    Ok(LicenseInfo {
        valid: true,
        ..info
    })
}

/// Get the current license status (trial/licensed/expired).
pub fn get_license_status() -> LicenseStatus {
    // Check if a stored license key is valid
    if let Some(key) = load_license_key() {
        if let Ok(info) = validate_license_key(&key) {
            return LicenseStatus {
                state: "licensed".into(),
                trial_days_remaining: 0,
                email: Some(info.email),
            };
        }
    }

    // Check trial
    let days_remaining = trial_days_remaining();
    if days_remaining > 0 {
        LicenseStatus {
            state: "trial".into(),
            trial_days_remaining: days_remaining,
            email: None,
        }
    } else {
        LicenseStatus {
            state: "expired".into(),
            trial_days_remaining: 0,
            email: None,
        }
    }
}

/// Activate a license key: validate and store.
pub fn activate_license(key: &str) -> Result<LicenseInfo, String> {
    let info = validate_license_key(key)?;
    save_license_key(key);
    Ok(info)
}

/// Get the number of trial days remaining.
pub fn trial_days_remaining() -> i64 {
    ensure_first_launch_recorded();

    let first_launch = get_first_launch_date();
    match first_launch {
        Some(date) => {
            let elapsed = Utc::now().signed_duration_since(date);
            let remaining = TRIAL_DAYS - elapsed.num_days();
            remaining.max(0)
        }
        None => TRIAL_DAYS,
    }
}

// --- UserDefaults helpers (via Core Foundation FFI) ---

fn ensure_first_launch_recorded() {
    if get_first_launch_date().is_none() {
        let now = Utc::now().to_rfc3339();
        set_user_default(FIRST_LAUNCH_KEY, &now);
    }
}

fn get_first_launch_date() -> Option<DateTime<Utc>> {
    let value = get_user_default(FIRST_LAUNCH_KEY)?;
    value.parse::<DateTime<Utc>>().ok()
}

fn save_license_key(key: &str) {
    set_user_default("sentrywall_license_key", key);
}

fn load_license_key() -> Option<String> {
    get_user_default("sentrywall_license_key")
}

// --- Core Foundation UserDefaults FFI ---

extern "C" {
    fn CFPreferencesSetAppValue(key: *const c_void, value: *const c_void, app_id: *const c_void);
    fn CFPreferencesAppSynchronize(app_id: *const c_void) -> bool;
    fn CFPreferencesCopyAppValue(key: *const c_void, app_id: *const c_void) -> *const c_void;
    fn CFStringCreateWithBytes(
        alloc: *const c_void,
        bytes: *const u8,
        num_bytes: isize,
        encoding: u32,
        is_external: bool,
    ) -> *const c_void;
    fn CFStringGetLength(string: *const c_void) -> isize;
    fn CFStringGetCString(
        string: *const c_void,
        buffer: *mut u8,
        buffer_size: isize,
        encoding: u32,
    ) -> bool;
    fn CFRelease(cf: *const c_void);
    fn CFGetTypeID(cf: *const c_void) -> usize;
    fn CFStringGetTypeID() -> usize;

    /// The CFString constant for "current application" preferences domain.
    /// This is NOT null — it's a real CFStringRef symbol.
    static kCFPreferencesCurrentApplication: *const c_void;
}

const K_CF_STRING_ENCODING_UTF8: u32 = 0x08000100;

fn cf_string(s: &str) -> *const c_void {
    unsafe {
        CFStringCreateWithBytes(
            std::ptr::null(),
            s.as_ptr(),
            s.len() as isize,
            K_CF_STRING_ENCODING_UTF8,
            false,
        )
    }
}

fn current_app_id() -> *const c_void {
    unsafe { kCFPreferencesCurrentApplication }
}

fn set_user_default(key: &str, value: &str) {
    unsafe {
        let cf_key = cf_string(key);
        let cf_value = cf_string(value);
        if cf_key.is_null() || cf_value.is_null() {
            if !cf_key.is_null() {
                CFRelease(cf_key);
            }
            if !cf_value.is_null() {
                CFRelease(cf_value);
            }
            return;
        }
        CFPreferencesSetAppValue(cf_key, cf_value, current_app_id());
        CFPreferencesAppSynchronize(current_app_id());
        CFRelease(cf_key);
        CFRelease(cf_value);
    }
}

fn get_user_default(key: &str) -> Option<String> {
    unsafe {
        let cf_key = cf_string(key);
        if cf_key.is_null() {
            return None;
        }
        let cf_value = CFPreferencesCopyAppValue(cf_key, current_app_id());
        CFRelease(cf_key);

        if cf_value.is_null() {
            return None;
        }

        // Verify it's a CFString
        if CFGetTypeID(cf_value) != CFStringGetTypeID() {
            CFRelease(cf_value);
            return None;
        }

        let len = CFStringGetLength(cf_value);
        let buf_size = (len * 4) + 1; // UTF-8 can be up to 4 bytes per character
        let mut buf = vec![0u8; buf_size as usize];

        let ok = CFStringGetCString(
            cf_value,
            buf.as_mut_ptr(),
            buf_size,
            K_CF_STRING_ENCODING_UTF8,
        );
        CFRelease(cf_value);

        if ok {
            let nul_pos = buf.iter().position(|&b| b == 0).unwrap_or(buf.len());
            Some(String::from_utf8_lossy(&buf[..nul_pos]).into_owned())
        } else {
            None
        }
    }
}
