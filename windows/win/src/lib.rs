//! Interactive 3D view window shared by the Explorer preview pane and the viewer app.
//! Left drag rotates, right or middle drag pans, wheel zooms, double-click resets.
//! Keys: 1–6 display modes, F or 0 reset, B dark background. Right-click (without dragging) opens a menu.
#![cfg(windows)]

use std::cell::RefCell;
use std::path::PathBuf;
use std::sync::Arc;

use pmx_core::{Mode, Scene, View};
use windows::core::{w, PCWSTR};
use windows::Win32::Foundation::{HINSTANCE, HWND, LPARAM, LRESULT, POINT, RECT, WPARAM};
use windows::Win32::Graphics::Gdi::*;
use windows::Win32::System::LibraryLoader::{GetModuleHandleExW, GET_MODULE_HANDLE_EX_FLAG_FROM_ADDRESS, GET_MODULE_HANDLE_EX_FLAG_UNCHANGED_REFCOUNT};
use windows::Win32::UI::Input::KeyboardAndMouse::{ReleaseCapture, SetCapture, SetFocus};
use windows::Win32::UI::WindowsAndMessaging::*;

pub const CLASS: PCWSTR = w!("PMXViewerModelView");
const WM_LOADED: u32 = WM_APP + 1;
const TIMER_HQ: usize = 1;
const LIGHT_BG: [f32; 3] = [0.93, 0.93, 0.93];
const DARK_BG: [f32; 3] = [0.13, 0.13, 0.14];

/// Menu command ids (also used by the viewer's menu bar)
pub const CMD_MODE0: u16 = 100; // +0..5
pub const CMD_RESET: u16 = 110;
pub const CMD_DARK: u16 = 111;

pub const MODE_NAMES: [&str; 6] = ["Textured", "Unlit", "Clay", "Textured + Wireframe", "Wireframe", "Normals"];

struct State {
    scene: Option<Arc<Scene>>,
    error: Option<String>,
    view: View,
    dark: bool,
    drag: Option<(i32, i32, u32)>,
    moved: bool,
    fast: bool,
    on_change: Option<Box<dyn Fn(HWND)>>,
}

thread_local! {
    static REGISTERED: RefCell<bool> = const { RefCell::new(false) };
}

fn module() -> HINSTANCE {
    let mut h = Default::default();
    unsafe {
        let _ = GetModuleHandleExW(
            GET_MODULE_HANDLE_EX_FLAG_FROM_ADDRESS | GET_MODULE_HANDLE_EX_FLAG_UNCHANGED_REFCOUNT,
            PCWSTR(module as *const () as *const u16),
            &mut h,
        );
    }
    h.into()
}

fn register() {
    REGISTERED.with(|r| {
        if *r.borrow() {
            return;
        }
        unsafe {
            let wc = WNDCLASSEXW {
                cbSize: std::mem::size_of::<WNDCLASSEXW>() as u32,
                style: CS_DBLCLKS | CS_HREDRAW | CS_VREDRAW,
                lpfnWndProc: Some(wndproc),
                hInstance: module(),
                hCursor: LoadCursorW(None, IDC_ARROW).unwrap_or_default(),
                lpszClassName: CLASS,
                ..Default::default()
            };
            RegisterClassExW(&wc);
        }
        *r.borrow_mut() = true;
    });
}

/// Creates the view as a child of `parent`. The model loads in the background; `path` may be None (empty view).
pub fn create(parent: HWND, rc: &RECT, path: Option<PathBuf>) -> HWND {
    register();
    let st = Box::new(RefCell::new(State {
        scene: None,
        error: None,
        view: View { background: Some(LIGHT_BG), ..Default::default() },
        dark: false,
        drag: None,
        moved: false,
        fast: false,
        on_change: None,
    }));
    let hwnd = unsafe {
        CreateWindowExW(
            WINDOW_EX_STYLE::default(),
            CLASS,
            w!(""),
            WS_CHILD | WS_VISIBLE | WS_CLIPSIBLINGS,
            rc.left,
            rc.top,
            rc.right - rc.left,
            rc.bottom - rc.top,
            parent,
            None,
            module(),
            Some(Box::into_raw(st) as *const _),
        )
        .unwrap_or_default()
    };
    if let Some(p) = path {
        load(hwnd, p);
    }
    hwnd
}

/// Loads a model into an existing view (background thread)
pub fn load(hwnd: HWND, path: PathBuf) {
    with(hwnd, |s| {
        s.scene = None;
        s.error = None;
    });
    let raw = hwnd.0 as isize;
    std::thread::spawn(move || {
        let r = std::panic::catch_unwind(|| pmx_core::open(&path).map_err(|e| e.to_string()))
            .unwrap_or_else(|_| Err("could not read this file".into()));
        let b = Box::into_raw(Box::new(r));
        unsafe {
            if PostMessageW(HWND(raw as *mut _), WM_LOADED, WPARAM(0), LPARAM(b as isize)).is_err() {
                drop(Box::from_raw(b));
            }
        }
    });
    unsafe {
        let _ = InvalidateRect(hwnd, None, true);
    }
}

/// Called whenever mode or background changes (the viewer uses it to update its menu checks)
pub fn on_change(hwnd: HWND, f: Box<dyn Fn(HWND)>) {
    with(hwnd, |s| s.on_change = Some(f));
}

pub fn mode(hwnd: HWND) -> Mode {
    with(hwnd, |s| s.view.mode).unwrap_or_default()
}

pub fn dark(hwnd: HWND) -> bool {
    with(hwnd, |s| s.dark).unwrap_or(false)
}

pub fn model_name(hwnd: HWND) -> Option<String> {
    with(hwnd, |s| s.scene.as_ref().map(|sc| sc.model().name.clone())).flatten()
}

/// Runs a menu command (mode, reset, background)
pub fn command(hwnd: HWND, id: u16) {
    with(hwnd, |s| match id {
        CMD_RESET => {
            let mode = s.view.mode;
            s.view = View { background: s.view.background, mode, ..Default::default() };
        }
        CMD_DARK => {
            s.dark = !s.dark;
            s.view.background = Some(if s.dark { DARK_BG } else { LIGHT_BG });
        }
        i if (CMD_MODE0..CMD_MODE0 + 6).contains(&i) => s.view.mode = Mode::ALL[(i - CMD_MODE0) as usize],
        _ => {}
    });
    let cb = with(hwnd, |s| s.on_change.take()).flatten();
    if let Some(f) = cb {
        f(hwnd);
        with(hwnd, |s| s.on_change = Some(f));
    }
    unsafe {
        let _ = InvalidateRect(hwnd, None, false);
    }
}

fn with<R>(hwnd: HWND, f: impl FnOnce(&mut State) -> R) -> Option<R> {
    unsafe {
        let p = GetWindowLongPtrW(hwnd, GWLP_USERDATA) as *const RefCell<State>;
        if p.is_null() {
            return None;
        }
        let mut b = (*p).try_borrow_mut().ok()?;
        Some(f(&mut b))
    }
}

fn xy(l: LPARAM) -> (i32, i32) {
    ((l.0 & 0xffff) as i16 as i32, ((l.0 >> 16) & 0xffff) as i16 as i32)
}

fn paint(hwnd: HWND) {
    unsafe {
        let mut ps = PAINTSTRUCT::default();
        let hdc = BeginPaint(hwnd, &mut ps);
        let mut rc = RECT::default();
        let _ = GetClientRect(hwnd, &mut rc);
        let (w, h) = ((rc.right - rc.left).max(1) as usize, (rc.bottom - rc.top).max(1) as usize);
        let frame = with(hwnd, |s| {
            let bg = s.view.background.unwrap_or(LIGHT_BG);
            match &s.scene {
                Some(sc) => {
                    let mut v = s.view.clone();
                    v.supersample = if s.fast { 1 } else { 2 };
                    // Very large windows: render at most ~1.2 MP while interacting
                    Ok(sc.render(w, h, &v))
                }
                None => Err((bg, s.error.clone().unwrap_or_else(|| "Loading…".into()))),
            }
        });
        match frame {
            Some(Ok(px)) => {
                let mut bgra = px;
                for p in bgra.chunks_exact_mut(4) {
                    p.swap(0, 2);
                }
                let bmi = BITMAPINFO {
                    bmiHeader: BITMAPINFOHEADER {
                        biSize: std::mem::size_of::<BITMAPINFOHEADER>() as u32,
                        biWidth: w as i32,
                        biHeight: -(h as i32),
                        biPlanes: 1,
                        biBitCount: 32,
                        biCompression: BI_RGB.0,
                        ..Default::default()
                    },
                    ..Default::default()
                };
                StretchDIBits(hdc, 0, 0, w as i32, h as i32, 0, 0, w as i32, h as i32, Some(bgra.as_ptr() as *const _), &bmi, DIB_RGB_COLORS, SRCCOPY);
            }
            Some(Err((bg, msg))) => {
                let br = CreateSolidBrush(windows::Win32::Foundation::COLORREF(
                    (bg[0] * 255.0) as u32 | ((bg[1] * 255.0) as u32) << 8 | ((bg[2] * 255.0) as u32) << 16,
                ));
                FillRect(hdc, &rc, br);
                let _ = DeleteObject(br);
                SetBkMode(hdc, TRANSPARENT);
                SetTextColor(hdc, windows::Win32::Foundation::COLORREF(0x606060));
                let mut t: Vec<u16> = msg.encode_utf16().collect();
                let mut r = rc;
                DrawTextW(hdc, &mut t, &mut r, DT_CENTER | DT_VCENTER | DT_SINGLELINE | DT_WORDBREAK);
            }
            None => {}
        }
        let _ = EndPaint(hwnd, &ps);
    }
}

fn redraw_fast(hwnd: HWND) {
    with(hwnd, |s| s.fast = true);
    unsafe {
        let _ = InvalidateRect(hwnd, None, false);
        let _ = UpdateWindow(hwnd);
        SetTimer(hwnd, TIMER_HQ, 180, None);
    }
}

fn menu(hwnd: HWND, x: i32, y: i32) {
    unsafe {
        let Ok(m) = CreatePopupMenu() else { return };
        let cur = mode(hwnd);
        for (i, name) in MODE_NAMES.iter().enumerate() {
            let label: Vec<u16> = format!("{name}\t{}\0", i + 1).encode_utf16().collect();
            let flags = if Mode::ALL[i] == cur { MF_STRING | MF_CHECKED } else { MF_STRING };
            let _ = AppendMenuW(m, flags, (CMD_MODE0 as usize) + i, PCWSTR(label.as_ptr()));
        }
        let _ = AppendMenuW(m, MF_SEPARATOR, 0, None);
        let _ = AppendMenuW(m, if dark(hwnd) { MF_STRING | MF_CHECKED } else { MF_STRING }, CMD_DARK as usize, w!("Dark background\tB"));
        let _ = AppendMenuW(m, MF_STRING, CMD_RESET as usize, w!("Reset view\tF"));
        let mut pt = POINT { x, y };
        let _ = ClientToScreen(hwnd, &mut pt);
        let id = TrackPopupMenu(m, TPM_RETURNCMD | TPM_RIGHTBUTTON, pt.x, pt.y, 0, hwnd, None);
        let _ = DestroyMenu(m);
        if id.0 != 0 {
            command(hwnd, id.0 as u16);
        }
    }
}

unsafe extern "system" fn wndproc(hwnd: HWND, msg: u32, wp: WPARAM, lp: LPARAM) -> LRESULT {
    match msg {
        WM_NCCREATE => {
            let cs = &*(lp.0 as *const CREATESTRUCTW);
            SetWindowLongPtrW(hwnd, GWLP_USERDATA, cs.lpCreateParams as isize);
        }
        WM_NCDESTROY => {
            let p = GetWindowLongPtrW(hwnd, GWLP_USERDATA) as *mut RefCell<State>;
            SetWindowLongPtrW(hwnd, GWLP_USERDATA, 0);
            if !p.is_null() {
                drop(Box::from_raw(p));
            }
        }
        WM_LOADED => {
            let r = Box::from_raw(lp.0 as *mut Result<Scene, String>);
            with(hwnd, |s| match *r {
                Ok(sc) => s.scene = Some(Arc::new(sc)),
                Err(e) => s.error = Some(e),
            });
            let cb = with(hwnd, |s| s.on_change.take()).flatten();
            if let Some(f) = cb {
                f(hwnd);
                with(hwnd, |s| s.on_change = Some(f));
            }
            let _ = InvalidateRect(hwnd, None, false);
            return LRESULT(0);
        }
        WM_ERASEBKGND => return LRESULT(1),
        WM_PAINT => {
            paint(hwnd);
            return LRESULT(0);
        }
        WM_TIMER if wp.0 == TIMER_HQ => {
            let _ = KillTimer(hwnd, TIMER_HQ);
            with(hwnd, |s| s.fast = false);
            let _ = InvalidateRect(hwnd, None, false);
            return LRESULT(0);
        }
        WM_LBUTTONDOWN | WM_RBUTTONDOWN | WM_MBUTTONDOWN => {
            let _ = SetFocus(hwnd);
            let (x, y) = xy(lp);
            with(hwnd, |s| {
                s.drag = Some((x, y, msg));
                s.moved = false;
            });
            SetCapture(hwnd);
            return LRESULT(0);
        }
        WM_MOUSEMOVE => {
            let (x, y) = xy(lp);
            let changed = with(hwnd, |s| {
                let Some((px, py, b)) = s.drag else { return false };
                let (dx, dy) = ((x - px) as f32, (y - py) as f32);
                if dx.abs() + dy.abs() < 1.0 {
                    return false;
                }
                s.moved = true;
                s.drag = Some((x, y, b));
                if b == WM_LBUTTONDOWN {
                    s.view.yaw -= dx * 0.45;
                    s.view.pitch = (s.view.pitch + dy * 0.45).clamp(-89.0, 89.0);
                } else {
                    let mut rc = RECT::default();
                    let _ = GetClientRect(hwnd, &mut rc);
                    let h = (rc.bottom - rc.top).max(1) as f32;
                    // One window height of drag moves about one model height at zoom 1
                    s.view.pan[0] += dx / h / s.view.zoom * 1.1;
                    s.view.pan[1] += dy / h / s.view.zoom * 1.1;
                }
                true
            });
            if changed == Some(true) {
                redraw_fast(hwnd);
            }
            return LRESULT(0);
        }
        WM_LBUTTONUP | WM_RBUTTONUP | WM_MBUTTONUP => {
            let _ = ReleaseCapture();
            let (x, y) = xy(lp);
            let ctx = with(hwnd, |s| {
                let c = msg == WM_RBUTTONUP && !s.moved;
                s.drag = None;
                c
            });
            if ctx == Some(true) {
                menu(hwnd, x, y);
            }
            return LRESULT(0);
        }
        WM_LBUTTONDBLCLK => {
            command(hwnd, CMD_RESET);
            return LRESULT(0);
        }
        WM_MOUSEWHEEL => {
            let d = ((wp.0 >> 16) & 0xffff) as i16 as f32 / 120.0;
            with(hwnd, |s| s.view.zoom = (s.view.zoom * 1.12f32.powf(d)).clamp(0.2, 40.0));
            redraw_fast(hwnd);
            return LRESULT(0);
        }
        WM_GETDLGCODE => return LRESULT(DLGC_WANTALLKEYS as isize),
        WM_KEYDOWN => {
            let k = wp.0 as u8;
            match k {
                b'1'..=b'6' => command(hwnd, CMD_MODE0 + (k - b'1') as u16),
                b'F' | b'0' => command(hwnd, CMD_RESET),
                b'B' => command(hwnd, CMD_DARK),
                _ => {}
            }
            return LRESULT(0);
        }
        _ => {}
    }
    DefWindowProcW(hwnd, msg, wp, lp)
}
