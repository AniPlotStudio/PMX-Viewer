//! Explorer preview pane handler: an interactive 3D view inside the preview pane.

use std::ffi::c_void;
use std::path::PathBuf;
use std::sync::Mutex;

use windows::core::{implement, IUnknown, Interface, Result, GUID, PCWSTR};
use windows::Win32::Foundation::{BOOL, E_FAIL, E_NOTIMPL, E_POINTER, HWND, RECT, S_FALSE};
use windows::Win32::System::Com::IStream;
use windows::Win32::System::Ole::{IObjectWithSite, IObjectWithSite_Impl, IOleWindow, IOleWindow_Impl};
use windows::Win32::UI::Input::KeyboardAndMouse::{GetFocus, SetFocus};
use windows::Win32::UI::Shell::PropertiesSystem::{IInitializeWithFile, IInitializeWithFile_Impl, IInitializeWithStream, IInitializeWithStream_Impl};
use windows::Win32::UI::Shell::{IInitializeWithItem, IInitializeWithItem_Impl, IPreviewHandler, IPreviewHandler_Impl, IShellItem};
use windows::Win32::UI::WindowsAndMessaging::{DestroyWindow, MoveWindow, SetParent, MSG};

use crate::{dlog, item_path, source_from_stream, Source, OBJECTS};

/// {6D1F3A52-8B7E-4C1D-9A0F-2E5B7C3D4F62} — PMX Viewer preview handler
pub const CLSID_PMX_PREVIEW: GUID = GUID::from_u128(0x6d1f3a52_8b7e_4c1d_9a0f_2e5b7c3d4f62);

struct Inner {
    src: Source,
    parent: HWND,
    rect: RECT,
    view: HWND,
    site: Option<IUnknown>,
}

#[implement(IPreviewHandler, IOleWindow, IObjectWithSite, IInitializeWithStream, IInitializeWithFile, IInitializeWithItem)]
pub struct Preview {
    inner: Mutex<Inner>,
}

impl Preview {
    pub fn new() -> Self {
        OBJECTS.fetch_add(1, std::sync::atomic::Ordering::SeqCst);
        Preview { inner: Mutex::new(Inner { src: Source::None, parent: HWND::default(), rect: RECT::default(), view: HWND::default(), site: None }) }
    }
}

impl Drop for Preview {
    fn drop(&mut self) {
        let v = self.inner.lock().map(|i| i.view).unwrap_or_default();
        if !v.0.is_null() {
            unsafe {
                let _ = DestroyWindow(v);
            }
        }
        OBJECTS.fetch_sub(1, std::sync::atomic::Ordering::SeqCst);
    }
}

impl IInitializeWithStream_Impl for Preview_Impl {
    fn Initialize(&self, stream: Option<&IStream>, _mode: u32) -> Result<()> {
        let s = stream.ok_or(windows::core::Error::from(E_POINTER))?;
        self.inner.lock().unwrap().src = source_from_stream(s)?;
        Ok(())
    }
}

impl IInitializeWithFile_Impl for Preview_Impl {
    fn Initialize(&self, path: &PCWSTR, _mode: u32) -> Result<()> {
        let p = unsafe { path.to_string() }.map_err(|_| windows::core::Error::from(E_FAIL))?;
        self.inner.lock().unwrap().src = Source::File(PathBuf::from(p));
        Ok(())
    }
}

impl IInitializeWithItem_Impl for Preview_Impl {
    fn Initialize(&self, item: Option<&IShellItem>, _mode: u32) -> Result<()> {
        self.inner.lock().unwrap().src = Source::File(item_path(item)?);
        Ok(())
    }
}

impl IPreviewHandler_Impl for Preview_Impl {
    fn SetWindow(&self, hwnd: HWND, prc: *const RECT) -> Result<()> {
        let mut i = self.inner.lock().unwrap();
        i.parent = hwnd;
        if !prc.is_null() {
            i.rect = unsafe { *prc };
        }
        if !i.view.0.is_null() {
            unsafe {
                let _ = SetParent(i.view, hwnd);
                let r = i.rect;
                let _ = MoveWindow(i.view, r.left, r.top, r.right - r.left, r.bottom - r.top, true);
            }
        }
        Ok(())
    }

    fn SetRect(&self, prc: *const RECT) -> Result<()> {
        if prc.is_null() {
            return Err(E_POINTER.into());
        }
        let mut i = self.inner.lock().unwrap();
        i.rect = unsafe { *prc };
        if !i.view.0.is_null() {
            let r = i.rect;
            unsafe {
                let _ = MoveWindow(i.view, r.left, r.top, r.right - r.left, r.bottom - r.top, true);
            }
        }
        Ok(())
    }

    fn DoPreview(&self) -> Result<()> {
        let mut i = self.inner.lock().unwrap();
        if !i.view.0.is_null() {
            return Ok(());
        }
        let path = match &i.src {
            Source::File(p) => p.clone(),
            Source::Bytes(b) => {
                // Network locations give only bytes: preview them without textures
                let p = std::env::temp_dir().join(format!("pmx-preview-{}.pmx", std::process::id()));
                std::fs::write(&p, b).map_err(|_| windows::core::Error::from(E_FAIL))?;
                p
            }
            Source::None => return Err(E_FAIL.into()),
        };
        dlog(&format!("preview {}", path.display()));
        let (parent, rect) = (i.parent, i.rect);
        i.view = pmx_win::create(parent, &rect, Some(path));
        if i.view.0.is_null() {
            return Err(E_FAIL.into());
        }
        Ok(())
    }

    fn Unload(&self) -> Result<()> {
        let mut i = self.inner.lock().unwrap();
        if !i.view.0.is_null() {
            unsafe {
                let _ = DestroyWindow(i.view);
            }
            i.view = HWND::default();
        }
        i.src = Source::None;
        Ok(())
    }

    fn SetFocus(&self) -> Result<()> {
        let v = self.inner.lock().unwrap().view;
        if !v.0.is_null() {
            unsafe {
                let _ = SetFocus(v);
            }
        }
        Ok(())
    }

    fn QueryFocus(&self) -> Result<HWND> {
        Ok(unsafe { GetFocus() })
    }

    fn TranslateAccelerator(&self, _msg: *const MSG) -> Result<()> {
        Err(S_FALSE.into())
    }
}

impl IOleWindow_Impl for Preview_Impl {
    fn GetWindow(&self) -> Result<HWND> {
        Ok(self.inner.lock().unwrap().view)
    }
    fn ContextSensitiveHelp(&self, _enter: BOOL) -> Result<()> {
        Err(E_NOTIMPL.into())
    }
}

impl IObjectWithSite_Impl for Preview_Impl {
    fn SetSite(&self, site: Option<&IUnknown>) -> Result<()> {
        self.inner.lock().unwrap().site = site.cloned();
        Ok(())
    }
    fn GetSite(&self, riid: *const GUID, out: *mut *mut c_void) -> Result<()> {
        match &self.inner.lock().unwrap().site {
            Some(s) => unsafe { s.query(riid, out).ok() },
            None => Err(E_FAIL.into()),
        }
    }
}

pub fn create(iid: *const GUID, out: *mut *mut c_void) -> Result<()> {
    let unk: IUnknown = Preview::new().into();
    unsafe { unk.query(iid, out).ok() }
}

#[allow(dead_code)]
fn _assert_interfaces(p: &IPreviewHandler, w: &IOleWindow, s: &IObjectWithSite, a: &IInitializeWithStream, b: &IInitializeWithFile, c: &IInitializeWithItem) {
    let _ = (p, w, s, a, b, c);
}
