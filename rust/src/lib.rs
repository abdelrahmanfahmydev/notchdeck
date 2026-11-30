//! C ABI for the NotchDeck metrics sampler.
//!
//! Swift calls three functions: `nd_init`, `nd_sample_json` and `nd_free`. The
//! snapshot crosses the boundary as JSON so the two languages share one
//! documented contract instead of a hand-maintained struct layout.

mod model;
mod rate;

#[cfg(target_os = "macos")]
mod macos;

#[cfg(not(target_os = "macos"))]
mod fallback {
    use crate::model::Snapshot;

    pub struct Sampler;

    impl Sampler {
        pub fn new() -> Sampler {
            Sampler
        }

        /// Other hosts build and test the pure model only; they have no Mach APIs.
        pub fn sample(&mut self) -> Snapshot {
            Snapshot::default()
        }
    }
}

#[cfg(target_os = "macos")]
use macos::Sampler as PlatformSampler;
#[cfg(not(target_os = "macos"))]
use fallback::Sampler as PlatformSampler;

use std::ffi::CString;
use std::os::raw::c_char;
use std::sync::Mutex;

static SAMPLER: Mutex<Option<PlatformSampler>> = Mutex::new(None);

/// Prepare the sampler. Returns 1 on success, 0 when the state is unusable.
#[no_mangle]
pub extern "C" fn nd_init() -> i32 {
    match SAMPLER.lock() {
        Ok(mut guard) => {
            if guard.is_none() {
                *guard = Some(PlatformSampler::new());
            }
            1
        }
        Err(_) => 0,
    }
}

/// Take one reading and return it as a heap JSON string, or NULL on failure.
/// The caller must hand the pointer back to `nd_free`.
#[no_mangle]
pub extern "C" fn nd_sample_json() -> *mut c_char {
    let Ok(mut guard) = SAMPLER.lock() else {
        return std::ptr::null_mut();
    };
    if guard.is_none() {
        *guard = Some(PlatformSampler::new());
    }
    let Some(sampler) = guard.as_mut() else {
        return std::ptr::null_mut();
    };
    match CString::new(sampler.sample().to_json()) {
        Ok(value) => value.into_raw(),
        Err(_) => std::ptr::null_mut(),
    }
}

/// Release a string returned by `nd_sample_json`.
#[no_mangle]
pub extern "C" fn nd_free(pointer: *mut c_char) {
    if pointer.is_null() {
        return;
    }
    unsafe {
        drop(CString::from_raw(pointer));
    }
}
