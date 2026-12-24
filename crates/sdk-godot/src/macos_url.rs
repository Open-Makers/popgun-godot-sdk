//! macOS `popgun://` custom URL scheme bridge.
//!
//! On macOS, LaunchServices delivers custom URL scheme opens (`popgun://...`) via an Apple Event
//! (`kInternetEventClass` / `kAEGetURL`) rather than CLI `argv`. Godot 4 does not forward `GURL`
//! events to `OS.get_cmdline_args()`, so we register a lightweight `NSAppleEventManager` handler
//! at GDExtension core init and expose the latest received URL to GDScript.

#[cfg(target_os = "macos")]
mod imp {
    use std::ffi::{CStr, c_char, c_void};
    use std::ptr;
    use std::sync::atomic::{AtomicBool, AtomicPtr, Ordering};
    use std::sync::{Mutex, Once};

    const K_INTERNET_EVENT_CLASS: u32 = u32::from_be_bytes(*b"GURL");
    const K_AE_GET_URL: u32 = u32::from_be_bytes(*b"GURL");
    const KEY_DIRECT_OBJECT: u32 = u32::from_be_bytes(*b"----");
    const MAX_URL_BYTES: usize = 512;

    static INSTALL_ONCE: Once = Once::new();
    static HAS_PENDING_URL: AtomicBool = AtomicBool::new(false);
    static PENDING_URL: Mutex<Option<String>> = Mutex::new(None);
    static ORIG_OPEN_URLS: AtomicPtr<c_void> = AtomicPtr::new(ptr::null_mut());

    type MsgSend0 = unsafe extern "C" fn(*mut c_void, *mut c_void) -> *mut c_void;
    type MsgSendUsize = unsafe extern "C" fn(*mut c_void, *mut c_void) -> usize;
    type MsgSendAtIndex = unsafe extern "C" fn(*mut c_void, *mut c_void, usize) -> *mut c_void;
    type MsgSendU32 = unsafe extern "C" fn(*mut c_void, *mut c_void, u32) -> *mut c_void;
    type MsgSendSetHandler =
        unsafe extern "C" fn(*mut c_void, *mut c_void, *mut c_void, *mut c_void, u32, u32);
    type OpenUrlsImp = unsafe extern "C" fn(*mut c_void, *mut c_void, *mut c_void, *mut c_void);

    #[link(name = "objc")]
    #[link(name = "Foundation", kind = "framework")]
    unsafe extern "C" {
        fn objc_getClass(name: *const c_char) -> *mut c_void;
        fn objc_allocateClassPair(
            superclass: *mut c_void,
            name: *const c_char,
            extra_bytes: usize,
        ) -> *mut c_void;
        fn objc_registerClassPair(cls: *mut c_void);
        fn class_addMethod(
            cls: *mut c_void,
            name: *mut c_void,
            imp: *const c_void,
            types: *const c_char,
        ) -> i8;
        fn class_getInstanceMethod(cls: *mut c_void, name: *mut c_void) -> *mut c_void;
        fn method_setImplementation(method: *mut c_void, imp: *const c_void) -> *mut c_void;
        fn sel_registerName(name: *const c_char) -> *mut c_void;
        fn objc_msgSend();
    }

    unsafe extern "C" fn handle_open_urls(
        this: *mut c_void,
        cmd: *mut c_void,
        app: *mut c_void,
        urls: *mut c_void,
    ) {
        if !urls.is_null() {
            // SAFETY: `urls` is an `NSArray<NSURL *>` passed by AppKit to
            // `-[NSApplicationDelegate application:openURLs:]`.
            unsafe {
                let msg_send_0: MsgSend0 = std::mem::transmute(objc_msgSend as *const ());
                let msg_send_usize: MsgSendUsize = std::mem::transmute(objc_msgSend as *const ());
                let msg_send_at: MsgSendAtIndex = std::mem::transmute(objc_msgSend as *const ());

                let sel_count = sel_registerName(c"count".as_ptr());
                let sel_at = sel_registerName(c"objectAtIndex:".as_ptr());
                let sel_abs = sel_registerName(c"absoluteString".as_ptr());
                let sel_utf8 = sel_registerName(c"UTF8String".as_ptr());

                let count = msg_send_usize(urls, sel_count);
                for idx in 0..count {
                    let ns_url = msg_send_at(urls, sel_at, idx);
                    if ns_url.is_null() {
                        continue;
                    }
                    let ns_str = msg_send_0(ns_url, sel_abs);
                    if ns_str.is_null() {
                        continue;
                    }
                    let c_ptr = msg_send_0(ns_str, sel_utf8) as *const c_char;
                    if c_ptr.is_null() {
                        continue;
                    }
                    if let Ok(url) = CStr::from_ptr(c_ptr).to_str() {
                        store_url(url);
                    }
                }
            }
        }

        let orig = ORIG_OPEN_URLS.load(Ordering::Acquire);
        if !orig.is_null() {
            // SAFETY: `orig` is the original IMP returned by `method_setImplementation` for
            // `-[GodotApplicationDelegate application:openURLs:]`.
            unsafe {
                let orig_fn: OpenUrlsImp = std::mem::transmute(orig);
                orig_fn(this, cmd, app, urls);
            }
        }
    }

    unsafe fn hook_godot_application_delegate() {
        // SAFETY: Swizzles `-[GodotApplicationDelegate application:openURLs:]` if the Godot
        // delegate class is present in this process (no-op in unit tests / non-Godot hosts).
        unsafe {
            let delegate_cls = objc_getClass(c"GodotApplicationDelegate".as_ptr());
            if delegate_cls.is_null() {
                return;
            }
            let sel_open_urls = sel_registerName(c"application:openURLs:".as_ptr());
            let method = class_getInstanceMethod(delegate_cls, sel_open_urls);
            if method.is_null() {
                return;
            }
            let orig = method_setImplementation(method, handle_open_urls as *const c_void);
            if !orig.is_null() && orig != handle_open_urls as *mut c_void {
                ORIG_OPEN_URLS.store(orig, Ordering::Release);
            }
        }
    }

    unsafe extern "C" fn handle_get_url_event(
        _self: *mut c_void,
        _cmd: *mut c_void,
        event: *mut c_void,
        _reply: *mut c_void,
    ) {
        if event.is_null() {
            return;
        }
        // SAFETY: `objc_msgSend` is cast to the exact non-variadic Objective-C method signatures
        // (required on ARM64 ABI), and all pointers are checked for null before dereferencing.
        unsafe {
            let msg_send_0: MsgSend0 = std::mem::transmute(objc_msgSend as *const ());
            let msg_send_u32: MsgSendU32 = std::mem::transmute(objc_msgSend as *const ());

            let sel_param = sel_registerName(c"paramDescriptorForKeyword:".as_ptr());
            let desc = msg_send_u32(event, sel_param, KEY_DIRECT_OBJECT);
            if desc.is_null() {
                return;
            }
            let sel_str = sel_registerName(c"stringValue".as_ptr());
            let ns_str = msg_send_0(desc, sel_str);
            if ns_str.is_null() {
                return;
            }
            let sel_utf8 = sel_registerName(c"UTF8String".as_ptr());
            let c_ptr = msg_send_0(ns_str, sel_utf8) as *const c_char;
            if c_ptr.is_null() {
                return;
            }
            if let Ok(url) = CStr::from_ptr(c_ptr).to_str() {
                store_url(url);
            }
        }
    }

    pub(super) fn is_popgun_url(raw: &str) -> bool {
        let Some((scheme, _rest)) = raw.split_once("://") else {
            return false;
        };
        if scheme.eq_ignore_ascii_case("popgun") {
            return true;
        }
        let Some(suffix) = scheme
            .get(..7)
            .filter(|p| p.eq_ignore_ascii_case("popgun-"))
            .and_then(|_| scheme.get(7..))
        else {
            return false;
        };
        !suffix.is_empty()
            && suffix
                .bytes()
                .all(|b| b.is_ascii_alphanumeric() || b == b'-')
    }

    pub(super) fn store_url(raw: &str) {
        let trimmed = raw.trim();
        if trimmed.len() > MAX_URL_BYTES {
            return;
        }
        if !is_popgun_url(trimmed) {
            return;
        }
        if let Ok(mut guard) = PENDING_URL.lock() {
            *guard = Some(trimmed.to_owned());
            HAS_PENDING_URL.store(true, Ordering::Release);
        }
    }

    pub(super) fn install_url_handler() {
        INSTALL_ONCE.call_once(|| {
            // SAFETY: Hooks `-[GodotApplicationDelegate application:openURLs:]` (primary delivery
            // path on macOS 10.13+ because Godot 4 implements `application:openURLs:`) and also
            // registers an `NSAppleEventManager` `'GURL'` handler as a fallback.
            unsafe {
                hook_godot_application_delegate();

                let mgr_cls = objc_getClass(c"NSAppleEventManager".as_ptr());
                let ns_object = objc_getClass(c"NSObject".as_ptr());
                if mgr_cls.is_null() || ns_object.is_null() {
                    return;
                }

                let msg_send_0: MsgSend0 = std::mem::transmute(objc_msgSend as *const ());
                let msg_send_set: MsgSendSetHandler =
                    std::mem::transmute(objc_msgSend as *const ());

                let sel_shared = sel_registerName(c"sharedAppleEventManager".as_ptr());
                let mgr = msg_send_0(mgr_cls, sel_shared);
                if mgr.is_null() {
                    return;
                }

                let sel_handle = sel_registerName(c"handleGetURLEvent:withReplyEvent:".as_ptr());
                let mut handler_cls = objc_getClass(c"PopgunUrlEventHandler".as_ptr());
                if handler_cls.is_null() {
                    handler_cls =
                        objc_allocateClassPair(ns_object, c"PopgunUrlEventHandler".as_ptr(), 0);
                    if handler_cls.is_null() {
                        return;
                    }
                    let _ = class_addMethod(
                        handler_cls,
                        sel_handle,
                        handle_get_url_event as *const c_void,
                        c"v@:@@".as_ptr(),
                    );
                    objc_registerClassPair(handler_cls);
                }

                let sel_new = sel_registerName(c"new".as_ptr());
                let handler = msg_send_0(handler_cls, sel_new);
                if handler.is_null() {
                    return;
                }

                let sel_set = sel_registerName(
                    c"setEventHandler:andSelector:forEventClass:andEventID:".as_ptr(),
                );
                msg_send_set(
                    mgr,
                    sel_set,
                    handler,
                    sel_handle,
                    K_INTERNET_EVENT_CLASS,
                    K_AE_GET_URL,
                );
            }
        });
    }

    pub(super) fn take_pending_launch_url() -> String {
        if !HAS_PENDING_URL.swap(false, Ordering::AcqRel) {
            return String::new();
        }
        PENDING_URL
            .lock()
            .ok()
            .and_then(|mut guard| guard.take())
            .unwrap_or_default()
    }
}

#[cfg(target_os = "macos")]
pub fn install_url_handler() {
    imp::install_url_handler();
}

#[cfg(not(target_os = "macos"))]
pub fn install_url_handler() {}

#[cfg(target_os = "macos")]
pub fn take_pending_launch_url() -> String {
    imp::take_pending_launch_url()
}

#[cfg(not(target_os = "macos"))]
pub fn take_pending_launch_url() -> String {
    String::new()
}

#[cfg(all(test, target_os = "macos"))]
mod tests {
    use super::*;

    #[test]
    fn install_url_handler_registers_without_crashing() {
        install_url_handler();
        // Idempotent second call.
        install_url_handler();
    }

    #[test]
    fn stores_and_drains_popgun_url() {
        imp::store_url("https://example.com/ignored");
        assert_eq!(take_pending_launch_url(), "");

        imp::store_url("popgun-bad!://1.2.3.4:7782");
        assert_eq!(take_pending_launch_url(), "");

        imp::store_url("  popgun://connect/1.2.3.4:7782  ");
        assert_eq!(take_pending_launch_url(), "popgun://connect/1.2.3.4:7782");
        assert_eq!(take_pending_launch_url(), "");

        imp::store_url("popgun-fps://1.2.3.4:7777");
        assert_eq!(take_pending_launch_url(), "popgun-fps://1.2.3.4:7777");
        assert_eq!(take_pending_launch_url(), "");
    }
}
