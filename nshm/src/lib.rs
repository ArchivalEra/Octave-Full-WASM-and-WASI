use std::ffi::{CStr, CString, c_char, c_int, c_void};
use std::slice;
use std::sync::{Arc, Mutex};

use nsh_core::prelude::*;

/// Semantic ABI version shared across `embed/oct_embed.h`, `cabi/`, `wasi/`, and `nshm/`.
pub const OCTAVE_EMBED_ABI_VERSION: u32 = 1;

type StdoutCb = Option<unsafe extern "C" fn(data: *const c_char, len: usize, user_data: *mut c_void)>;

unsafe extern "C" {
    fn oct_init(octave_home: *const c_char) -> c_int;
    fn oct_shutdown();
    fn oct_eval(code: *const c_char) -> c_int;
    fn oct_eval_json(expr: *const c_char) -> *mut c_char;
    fn oct_free(ptr: *mut c_char);
    fn oct_interrupt();
    fn oct_set_stdout_cb(cb: StdoutCb, user_data: *mut c_void);
}

static ENGINE_LOCK: Mutex<()> = Mutex::new(());

unsafe extern "C" fn capture_stdout(data: *const c_char, len: usize, user_data: *mut c_void) {
    if data.is_null() || user_data.is_null() || len == 0 {
        return;
    }
    let bytes = unsafe { slice::from_raw_parts(data.cast::<u8>(), len) };
    let buf = unsafe { &*(user_data as *const Mutex<Vec<u8>>) };
    if let Ok(mut guard) = buf.lock() {
        guard.extend_from_slice(bytes);
    }
}

/// Register the UI-decoupled GNU Octave engine class under module specifier `"octave"`.
#[native_module("octave")]
fn native(registry: &mut Registry) {
    registry.class::<Octave>();
}

/// Headless GNU Octave 11.3.0 engine handle exposed to Native Shell apps via `embed/oct_embed.h`.
#[class]
pub struct Octave {
    alive: bool,
    stdout_buf: Arc<Mutex<Vec<u8>>>,
}

#[class]
impl Octave {
    /// Initialize the Octave interpreter using `octave_home` (empty string uses `OCTAVE_HOME`).
    pub fn new(octave_home: String) -> Result<Self, String> {
        let _guard = ENGINE_LOCK
            .lock()
            .map_err(|_| "octave engine lock poisoned".to_string())?;
        let c_home = if octave_home.is_empty() {
            None
        } else {
            Some(CString::new(octave_home).map_err(|e| format!("invalid octave_home: {e}"))?)
        };
        let home_ptr = c_home.as_ref().map_or(std::ptr::null(), |s| s.as_ptr());
        let stdout_buf = Arc::new(Mutex::new(Vec::new()));
        let cb_ptr = Arc::as_ptr(&stdout_buf) as *mut c_void;
        let rc = unsafe {
            oct_set_stdout_cb(Some(capture_stdout), cb_ptr);
            oct_init(home_ptr)
        };
        if rc != 0 {
            unsafe {
                oct_set_stdout_cb(None, std::ptr::null_mut());
            }
            return Err(format!("oct_init failed with status {rc}"));
        }
        Ok(Self {
            alive: true,
            stdout_buf,
        })
    }

    /// Return the semantic ABI version shared with C-ABI and WASI targets.
    pub fn abi_version(&self) -> u32 {
        OCTAVE_EMBED_ABI_VERSION
    }

    /// Evaluate Octave statements and return captured stdout.
    pub fn eval(&mut self, code: String) -> Result<String, String> {
        if !self.alive {
            return Err("octave engine has been shut down".to_string());
        }
        let _guard = ENGINE_LOCK
            .lock()
            .map_err(|_| "octave engine lock poisoned".to_string())?;
        let c_code = CString::new(code).map_err(|e| format!("invalid code string: {e}"))?;
        if let Ok(mut buf) = self.stdout_buf.lock() {
            buf.clear();
        }
        let cb_ptr = Arc::as_ptr(&self.stdout_buf) as *mut c_void;
        let rc = unsafe {
            oct_set_stdout_cb(Some(capture_stdout), cb_ptr);
            oct_eval(c_code.as_ptr())
        };
        let out = self
            .stdout_buf
            .lock()
            .map(|b| String::from_utf8_lossy(&b).into_owned())
            .map_err(|_| "stdout buffer lock poisoned".to_string())?;
        if rc != 0 {
            return Err(format!("oct_eval failed (rc={rc}): {out}"));
        }
        Ok(out)
    }

    /// Evaluate an Octave expression and return its JSON-encoded value.
    pub fn eval_json(&mut self, expr: String) -> Result<String, String> {
        if !self.alive {
            return Err("octave engine has been shut down".to_string());
        }
        let _guard = ENGINE_LOCK
            .lock()
            .map_err(|_| "octave engine lock poisoned".to_string())?;
        let c_expr = CString::new(expr).map_err(|e| format!("invalid expr string: {e}"))?;
        let raw = unsafe { oct_eval_json(c_expr.as_ptr()) };
        if raw.is_null() {
            return Err("oct_eval_json returned null".to_string());
        }
        let text = unsafe { CStr::from_ptr(raw) }.to_string_lossy().into_owned();
        unsafe { oct_free(raw) };
        Ok(text)
    }

    /// Request cooperative interruption of the running Octave evaluation.
    pub fn interrupt(&self) {
        unsafe { oct_interrupt() };
    }

    /// Shut down the underlying Octave interpreter and release callback state.
    pub fn shutdown(&mut self) {
        if !self.alive {
            return;
        }
        if let Ok(_guard) = ENGINE_LOCK.lock() {
            unsafe {
                oct_set_stdout_cb(None, std::ptr::null_mut());
                oct_shutdown();
            }
        }
        self.alive = false;
    }
}

impl Drop for Octave {
    fn drop(&mut self) {
        self.shutdown();
    }
}
