//! Windows Explorer thumbnail provider for .pmx files.
//! Runs inside explorer.exe (DisableProcessIsolation=1) so it gets the file path and can load textures
//! that sit next to the model; every entry point catches panics so a bad file can never take Explorer down.
#![cfg(windows)]
#![allow(non_snake_case)]

mod preview;

use std::ffi::c_void;
use std::panic::{catch_unwind, AssertUnwindSafe};
use std::path::PathBuf;
use std::sync::atomic::{AtomicI32, Ordering};
use std::sync::Mutex;

use windows::core::{implement, IUnknown, Interface, Result, GUID, HRESULT, PCWSTR};
use windows::Win32::Foundation::{BOOL, CLASS_E_CLASSNOTAVAILABLE, CLASS_E_NOAGGREGATION, E_FAIL, E_POINTER, S_FALSE, S_OK};
use windows::Win32::Graphics::Gdi::{CreateDIBSection, BITMAPINFO, BITMAPINFOHEADER, BI_RGB, DIB_RGB_COLORS, HBITMAP};
use windows::Win32::System::Com::{IClassFactory, IClassFactory_Impl, IStream, STREAM_SEEK_SET};
use windows::Win32::UI::Shell::PropertiesSystem::{IInitializeWithFile, IInitializeWithFile_Impl, IInitializeWithStream, IInitializeWithStream_Impl};
use windows::Win32::UI::Shell::{IInitializeWithItem, IInitializeWithItem_Impl, IShellItem, IThumbnailProvider, IThumbnailProvider_Impl, SIGDN_FILESYSPATH, WTSAT_ARGB, WTS_ALPHATYPE};

/// {6D1F3A52-8B7E-4C1D-9A0F-2E5B7C3D4F61} — PMX Viewer thumbnail provider
pub const CLSID_PMX_THUMB: GUID = GUID::from_u128(0x6d1f3a52_8b7e_4c1d_9a0f_2e5b7c3d4f61);

pub(crate) static OBJECTS: AtomicI32 = AtomicI32::new(0);

/// Diagnostics: when %USERPROFILE%\AppData\LocalLow\pmx-viewer-debug exists, append one line per event to
/// pmx-viewer-debug.log next to it (LocalLow, because the shell may run us at low integrity)
pub(crate) fn dlog(msg: &str) {
    let dir = PathBuf::from(std::env::var("USERPROFILE").unwrap_or_default()).join("AppData\\LocalLow");
    if dir.join("pmx-viewer-debug").exists() {
        use std::io::Write;
        if let Ok(mut f) = std::fs::OpenOptions::new().create(true).append(true).open(dir.join("pmx-viewer-debug.log")) {
            let _ = writeln!(f, "[pid {}] {msg}", std::process::id());
        }
    }
}

pub(crate) enum Source {
    None,
    File(PathBuf),
    Bytes(Vec<u8>),
}

#[implement(IThumbnailProvider, IInitializeWithFile, IInitializeWithItem, IInitializeWithStream)]
struct Provider {
    src: Mutex<Source>,
}

impl Provider {
    fn new() -> Self {
        OBJECTS.fetch_add(1, Ordering::SeqCst);
        Provider { src: Mutex::new(Source::None) }
    }
}

impl Drop for Provider {
    fn drop(&mut self) {
        OBJECTS.fetch_sub(1, Ordering::SeqCst);
    }
}

impl IInitializeWithFile_Impl for Provider_Impl {
    fn Initialize(&self, path: &PCWSTR, _mode: u32) -> Result<()> {
        let p = unsafe { path.to_string() }.map_err(|_| windows::core::Error::from(E_FAIL))?;
        dlog(&format!("init file {p}"));
        *self.src.lock().unwrap() = Source::File(PathBuf::from(p));
        Ok(())
    }
}

impl IInitializeWithItem_Impl for Provider_Impl {
    fn Initialize(&self, item: Option<&IShellItem>, _mode: u32) -> Result<()> {
        *self.src.lock().unwrap() = Source::File(item_path(item)?);
        Ok(())
    }
}

/// Turns the stream the shell hands us into a file path when possible (so textures can be found), else bytes
pub(crate) fn source_from_stream(s: &IStream) -> Result<Source> {
    unsafe {
        let mut st = windows::Win32::System::Com::STATSTG::default();
        if s.Stat(&mut st, windows::Win32::System::Com::STATFLAG_DEFAULT).is_ok() && !st.pwcsName.is_null() {
            let name = st.pwcsName.to_string().unwrap_or_default();
            windows::Win32::System::Com::CoTaskMemFree(Some(st.pwcsName.0 as *const c_void));
            let p = PathBuf::from(&name);
            let p = if p.is_absolute() { p } else { find_open_file(&name, st.cbSize).unwrap_or(p) };
            dlog(&format!("stream {name} -> {}", p.display()));
            if p.is_absolute() && p.is_file() {
                return Ok(Source::File(p));
            }
        }
    }
    let mut data = Vec::new();
    let mut buf = vec![0u8; 1 << 16];
    unsafe {
        s.Seek(0, STREAM_SEEK_SET, None)?;
        loop {
            let mut got = 0u32;
            let hr = s.Read(buf.as_mut_ptr() as *mut c_void, buf.len() as u32, Some(&mut got));
            if hr.is_err() {
                return Err(hr.into());
            }
            if got == 0 {
                break;
            }
            data.extend_from_slice(&buf[..got as usize]);
            if data.len() > 512 << 20 {
                return Err(E_FAIL.into());
            }
        }
    }
    Ok(Source::Bytes(data))
}

pub(crate) fn item_path(item: Option<&IShellItem>) -> Result<PathBuf> {
    let item = item.ok_or(windows::core::Error::from(E_POINTER))?;
    unsafe {
        let w = item.GetDisplayName(SIGDN_FILESYSPATH)?;
        let s = w.to_string().map_err(|_| windows::core::Error::from(E_FAIL));
        windows::Win32::System::Com::CoTaskMemFree(Some(w.0 as *const c_void));
        Ok(PathBuf::from(s?))
    }
}

impl IInitializeWithStream_Impl for Provider_Impl {
    fn Initialize(&self, stream: Option<&IStream>, _mode: u32) -> Result<()> {
        let s = stream.ok_or(windows::core::Error::from(E_POINTER))?;
        *self.src.lock().unwrap() = source_from_stream(s)?;
        Ok(())
    }
}

impl IThumbnailProvider_Impl for Provider_Impl {
    fn GetThumbnail(&self, cx: u32, phbmp: *mut HBITMAP, alpha: *mut WTS_ALPHATYPE) -> Result<()> {
        if phbmp.is_null() || alpha.is_null() {
            return Err(E_POINTER.into());
        }
        let size = cx.clamp(16, 1024) as usize;
        dlog(&format!("get thumbnail {cx}"));
        let rendered = catch_unwind(AssertUnwindSafe(|| {
            let scene = match &*self.src.lock().ok()? {
                Source::File(p) => pmx_core::open(p).ok()?,
                Source::Bytes(b) => pmx_core::open_bytes(b, None).ok()?,
                Source::None => return None,
            };
            let view = scene.thumbnail_view();
            Some(scene.render(size, size, &view))
        }));
        let px = match rendered {
            Ok(Some(px)) => px,
            _ => return Err(E_FAIL.into()),
        };
        unsafe {
            let mut bmi = BITMAPINFO::default();
            bmi.bmiHeader = BITMAPINFOHEADER {
                biSize: std::mem::size_of::<BITMAPINFOHEADER>() as u32,
                biWidth: size as i32,
                biHeight: -(size as i32), // top-down
                biPlanes: 1,
                biBitCount: 32,
                biCompression: BI_RGB.0,
                ..Default::default()
            };
            let mut bits: *mut c_void = std::ptr::null_mut();
            let hbmp = CreateDIBSection(None, &bmi, DIB_RGB_COLORS, &mut bits, None, 0)?;
            let dst = std::slice::from_raw_parts_mut(bits as *mut u8, size * size * 4);
            for (d, s) in dst.chunks_exact_mut(4).zip(px.chunks_exact(4)) {
                d[0] = s[2];
                d[1] = s[1];
                d[2] = s[0];
                d[3] = s[3];
            }
            *phbmp = hbmp;
            *alpha = WTSAT_ARGB;
        }
        Ok(())
    }
}

/// The shell runs thumbnail providers in an isolated surrogate and hands them only a stream named after the
/// file. To find textures that sit next to the model we need the full path: the surrogate opened the file, so
/// look through this process's own handles for an open disk file with that name and size.
fn find_open_file(name: &str, size: u64) -> Option<PathBuf> {
    use windows::Win32::Foundation::HANDLE;
    use windows::Win32::Storage::FileSystem::{GetFileSizeEx, GetFileType, GetFinalPathNameByHandleW, FILE_NAME_NORMALIZED, FILE_TYPE_DISK};
    let want = name.to_lowercase();
    for v in (4..0x4_0000usize).step_by(4) {
        let h = HANDLE(v as *mut c_void);
        unsafe {
            if GetFileType(h) != FILE_TYPE_DISK {
                continue;
            }
            let mut sz = 0i64;
            if GetFileSizeEx(h, &mut sz).is_err() || sz as u64 != size {
                continue;
            }
            let mut buf = [0u16; 1024];
            let n = GetFinalPathNameByHandleW(h, &mut buf, FILE_NAME_NORMALIZED) as usize;
            if n == 0 || n >= buf.len() {
                continue;
            }
            let s = String::from_utf16_lossy(&buf[..n]);
            let s = s.strip_prefix("\\\\?\\UNC\\").map(|r| format!("\\\\{r}")).unwrap_or_else(|| s.trim_start_matches("\\\\?\\").to_string());
            let p = PathBuf::from(&s);
            if p.file_name().map(|f| f.to_string_lossy().to_lowercase() == want).unwrap_or(false) {
                return Some(p);
            }
        }
    }
    None
}

#[implement(IClassFactory)]
struct Factory {
    preview: bool,
}

impl IClassFactory_Impl for Factory_Impl {
    fn CreateInstance(&self, outer: Option<&IUnknown>, iid: *const GUID, out: *mut *mut c_void) -> Result<()> {
        if out.is_null() || iid.is_null() {
            return Err(E_POINTER.into());
        }
        unsafe { *out = std::ptr::null_mut() };
        if outer.is_some() {
            return Err(CLASS_E_NOAGGREGATION.into());
        }
        if self.preview {
            return preview::create(iid, out);
        }
        let unk: IUnknown = Provider::new().into();
        unsafe { unk.query(iid, out).ok() }
    }
    fn LockServer(&self, _lock: BOOL) -> Result<()> {
        Ok(())
    }
}

#[no_mangle]
extern "system" fn DllGetClassObject(clsid: *const GUID, iid: *const GUID, out: *mut *mut c_void) -> HRESULT {
    if clsid.is_null() || iid.is_null() || out.is_null() {
        return E_POINTER;
    }
    unsafe {
        *out = std::ptr::null_mut();
        let preview = *clsid == preview::CLSID_PMX_PREVIEW;
        if *clsid != CLSID_PMX_THUMB && !preview {
            return CLASS_E_CLASSNOTAVAILABLE;
        }
        let f: IClassFactory = Factory { preview }.into();
        f.query(iid, out)
    }
}

#[no_mangle]
extern "system" fn DllCanUnloadNow() -> HRESULT {
    if OBJECTS.load(Ordering::SeqCst) == 0 {
        S_OK
    } else {
        S_FALSE
    }
}
