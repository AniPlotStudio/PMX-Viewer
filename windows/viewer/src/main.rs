//! PMX Viewer for Windows: open a .pmx and look at it from any angle.
//!   PMXViewer.exe [model.pmx]
//!   PMXViewer.exe --selftest <model.pmx> <outdir>   drives the real window through every mode and gesture, saving PNGs
#![cfg_attr(not(debug_assertions), windows_subsystem = "windows")]

#[cfg(not(windows))]
fn main() {}

#[cfg(windows)]
fn main() {
    app::run();
}

#[cfg(windows)]
mod app {
    use std::path::PathBuf;
    use windows::core::{w, PCWSTR};
    use windows::Win32::Foundation::*;
    use windows::Win32::Graphics::Gdi::*;
    use windows::Win32::System::LibraryLoader::GetModuleHandleW;
    use windows::Win32::UI::Controls::Dialogs::{GetOpenFileNameW, OFN_FILEMUSTEXIST, OPENFILENAMEW};
    use windows::Win32::UI::HiDpi::{SetProcessDpiAwarenessContext, DPI_AWARENESS_CONTEXT_PER_MONITOR_AWARE_V2};
    use windows::Win32::UI::Shell::{DragAcceptFiles, DragFinish, DragQueryFileW, HDROP};
    use windows::Win32::UI::WindowsAndMessaging::*;

    const CMD_OPEN: u16 = 1;
    const CMD_EXIT: u16 = 2;
    static mut VIEW: HWND = HWND(std::ptr::null_mut());
    static mut MAIN: HWND = HWND(std::ptr::null_mut());

    fn wide(s: &str) -> Vec<u16> {
        s.encode_utf16().chain(Some(0)).collect()
    }

    pub fn run() {
        let args: Vec<String> = std::env::args().collect();
        unsafe {
            let _ = SetProcessDpiAwarenessContext(DPI_AWARENESS_CONTEXT_PER_MONITOR_AWARE_V2);
            let hinst = GetModuleHandleW(None).unwrap();
            let icon = LoadIconW(hinst, PCWSTR(1 as _)).unwrap_or_default();
            let wc = WNDCLASSEXW {
                cbSize: std::mem::size_of::<WNDCLASSEXW>() as u32,
                lpfnWndProc: Some(wndproc),
                hInstance: hinst.into(),
                hCursor: LoadCursorW(None, IDC_ARROW).unwrap_or_default(),
                hIcon: icon,
                lpszClassName: w!("PMXViewerMain"),
                ..Default::default()
            };
            RegisterClassExW(&wc);
            let menu = build_menu();
            let hwnd = CreateWindowExW(
                WS_EX_ACCEPTFILES,
                w!("PMXViewerMain"),
                w!("PMX Viewer"),
                WS_OVERLAPPEDWINDOW | WS_CLIPCHILDREN,
                CW_USEDEFAULT,
                CW_USEDEFAULT,
                1000,
                800,
                None,
                menu,
                hinst,
                None,
            )
            .unwrap();
            MAIN = hwnd;
            let mut rc = RECT::default();
            let _ = GetClientRect(hwnd, &mut rc);
            let selftest = args.get(1).map(|a| a == "--selftest").unwrap_or(false);
            let model = if selftest { args.get(2) } else { args.get(1) }.map(PathBuf::from);
            VIEW = pmx_win::create(hwnd, &rc, model);
            pmx_win::on_change(VIEW, Box::new(|v| refresh(v)));
            DragAcceptFiles(hwnd, true);
            let _ = ShowWindow(hwnd, SW_SHOW);
            if selftest {
                let out = PathBuf::from(args.get(3).cloned().unwrap_or_else(|| ".".into()));
                std::thread::spawn(move || selftest_driver(out));
            }
            let mut msg = MSG::default();
            while GetMessageW(&mut msg, None, 0, 0).into() {
                let _ = TranslateMessage(&msg);
                DispatchMessageW(&msg);
            }
        }
    }

    unsafe fn build_menu() -> HMENU {
        let bar = CreateMenu().unwrap();
        let file = CreatePopupMenu().unwrap();
        let _ = AppendMenuW(file, MF_STRING, CMD_OPEN as usize, w!("&Open…\tCtrl+O"));
        let _ = AppendMenuW(file, MF_SEPARATOR, 0, None);
        let _ = AppendMenuW(file, MF_STRING, CMD_EXIT as usize, w!("E&xit"));
        let _ = AppendMenuW(bar, MF_POPUP, file.0 as usize, w!("&File"));
        let view = CreatePopupMenu().unwrap();
        for (i, name) in pmx_win::MODE_NAMES.iter().enumerate() {
            let label = wide(&format!("{name}\t{}", i + 1));
            let _ = AppendMenuW(view, MF_STRING, (pmx_win::CMD_MODE0 as usize) + i, PCWSTR(label.as_ptr()));
        }
        let _ = AppendMenuW(view, MF_SEPARATOR, 0, None);
        let _ = AppendMenuW(view, MF_STRING, pmx_win::CMD_DARK as usize, w!("Dark background\tB"));
        let _ = AppendMenuW(view, MF_STRING, pmx_win::CMD_RESET as usize, w!("Reset view\tF"));
        let _ = AppendMenuW(bar, MF_POPUP, view.0 as usize, w!("&View"));
        bar
    }

    /// Menu checks and window title follow the view
    fn refresh(v: HWND) {
        unsafe {
            let menu = GetMenu(MAIN);
            let mode = pmx_win::mode(v);
            for (i, m) in pmx_core::Mode::ALL.iter().enumerate() {
                let f = if *m == mode { MF_CHECKED } else { MF_UNCHECKED };
                CheckMenuItem(menu, pmx_win::CMD_MODE0 as u32 + i as u32, f.0);
            }
            CheckMenuItem(menu, pmx_win::CMD_DARK as u32, if pmx_win::dark(v) { MF_CHECKED.0 } else { MF_UNCHECKED.0 });
            if let Some(name) = pmx_win::model_name(v) {
                let t = wide(&format!("{name} — PMX Viewer"));
                let _ = SetWindowTextW(MAIN, PCWSTR(t.as_ptr()));
            }
        }
    }

    unsafe fn open_dialog(hwnd: HWND) {
        let mut buf = [0u16; 1024];
        let filter = wide("MMD models (*.pmx)\0*.pmx\0All files\0*.*\0");
        let mut ofn = OPENFILENAMEW {
            lStructSize: std::mem::size_of::<OPENFILENAMEW>() as u32,
            hwndOwner: hwnd,
            lpstrFilter: PCWSTR(filter.as_ptr()),
            lpstrFile: windows::core::PWSTR(buf.as_mut_ptr()),
            nMaxFile: buf.len() as u32,
            Flags: OFN_FILEMUSTEXIST,
            ..Default::default()
        };
        if GetOpenFileNameW(&mut ofn).as_bool() {
            let n = buf.iter().position(|c| *c == 0).unwrap_or(0);
            pmx_win::load(VIEW, PathBuf::from(String::from_utf16_lossy(&buf[..n])));
        }
    }

    unsafe extern "system" fn wndproc(hwnd: HWND, msg: u32, wp: WPARAM, lp: LPARAM) -> LRESULT {
        match msg {
            WM_SIZE => {
                let (w, h) = ((lp.0 & 0xffff) as i32, ((lp.0 >> 16) & 0xffff) as i32);
                if !VIEW.0.is_null() {
                    let _ = MoveWindow(VIEW, 0, 0, w, h, true);
                }
                return LRESULT(0);
            }
            WM_SETFOCUS => {
                let _ = windows::Win32::UI::Input::KeyboardAndMouse::SetFocus(VIEW);
                return LRESULT(0);
            }
            WM_COMMAND => {
                let id = (wp.0 & 0xffff) as u16;
                match id {
                    CMD_OPEN => open_dialog(hwnd),
                    CMD_EXIT => {
                        let _ = DestroyWindow(hwnd);
                    }
                    _ => pmx_win::command(VIEW, id),
                }
                return LRESULT(0);
            }
            WM_KEYDOWN if wp.0 == 'O' as usize => {
                open_dialog(hwnd);
                return LRESULT(0);
            }
            WM_DROPFILES => {
                let drop = HDROP(wp.0 as *mut _);
                let mut buf = [0u16; 1024];
                let n = DragQueryFileW(drop, 0, Some(&mut buf)) as usize;
                DragFinish(drop);
                if n > 0 {
                    pmx_win::load(VIEW, PathBuf::from(String::from_utf16_lossy(&buf[..n])));
                }
                return LRESULT(0);
            }
            WM_DESTROY => {
                PostQuitMessage(0);
                return LRESULT(0);
            }
            _ => {}
        }
        DefWindowProcW(hwnd, msg, wp, lp)
    }

    /// Saves what the view window currently shows (client area) as PNG
    fn grab(path: &std::path::Path) {
        unsafe {
            let v = VIEW;
            let mut rc = RECT::default();
            let _ = GetClientRect(v, &mut rc);
            let (w, h) = (rc.right, rc.bottom);
            let wdc = GetDC(v);
            let mdc = CreateCompatibleDC(wdc);
            let bmp = CreateCompatibleBitmap(wdc, w, h);
            let old = SelectObject(mdc, bmp);
            let _ = BitBlt(mdc, 0, 0, w, h, wdc, 0, 0, SRCCOPY);
            let mut bmi = BITMAPINFO::default();
            bmi.bmiHeader = BITMAPINFOHEADER {
                biSize: std::mem::size_of::<BITMAPINFOHEADER>() as u32,
                biWidth: w,
                biHeight: -h,
                biPlanes: 1,
                biBitCount: 32,
                biCompression: BI_RGB.0,
                ..Default::default()
            };
            let mut px = vec![0u8; (w * h * 4) as usize];
            GetDIBits(mdc, bmp, 0, h as u32, Some(px.as_mut_ptr() as *mut _), &mut bmi, DIB_RGB_COLORS);
            SelectObject(mdc, old);
            let _ = DeleteObject(bmp);
            let _ = DeleteDC(mdc);
            ReleaseDC(v, wdc);
            for p in px.chunks_exact_mut(4) {
                p.swap(0, 2);
                p[3] = 255;
            }
            let _ = image::save_buffer(path, &px, w as u32, h as u32, image::ColorType::Rgba8);
        }
    }

    fn post(msg: u32, wp: usize, lp: isize) {
        unsafe {
            let _ = SendMessageW(VIEW, msg, WPARAM(wp), LPARAM(lp));
        }
    }

    /// Menu command through the main window, so it runs on the UI thread like a real click
    fn cmd(id: u16) {
        unsafe {
            let _ = SendMessageW(MAIN, WM_COMMAND, WPARAM(id as usize), LPARAM(0));
        }
    }

    fn at(x: i32, y: i32) -> isize {
        ((y as isize & 0xffff) << 16) | (x as isize & 0xffff)
    }

    /// Runs on a helper thread: waits for the model, then exercises modes and gestures through window messages
    fn selftest_driver(out: PathBuf) {
        use std::time::Duration;
        let _ = std::fs::create_dir_all(&out);
        for _ in 0..300 {
            let mut buf = [0u16; 512];
            let n = unsafe { GetWindowTextW(MAIN, &mut buf) } as usize;
            if String::from_utf16_lossy(&buf[..n]).contains('—') {
                break;
            }
            std::thread::sleep(Duration::from_millis(100));
        }
        let settle = || std::thread::sleep(Duration::from_millis(900));
        let step = |name: &str| {
            settle();
            grab(&out.join(format!("{name}.png")));
        };
        step("start");
        for i in 0..6u16 {
            cmd(pmx_win::CMD_MODE0 + i);
            step(&format!("mode{}", i + 1));
        }
        cmd(pmx_win::CMD_MODE0);
        settle();
        // rotate: left drag 160 px to the right
        post(WM_LBUTTONDOWN, 1, at(300, 300));
        for k in 1..=8 {
            post(WM_MOUSEMOVE, 1, at(300 + k * 20, 300));
        }
        post(WM_LBUTTONUP, 0, at(460, 300));
        step("rotate");
        // zoom: three wheel notches in
        for _ in 0..3 {
            post(WM_MOUSEWHEEL, (120usize) << 16, at(300, 300));
        }
        step("zoom");
        // pan: right drag 120 px up
        post(WM_RBUTTONDOWN, 2, at(300, 300));
        for k in 1..=6 {
            post(WM_MOUSEMOVE, 2, at(300, 300 - k * 20));
        }
        post(WM_RBUTTONUP, 0, at(300, 180));
        step("pan");
        unsafe {
            let _ = PostMessageW(MAIN, WM_CLOSE, WPARAM(0), LPARAM(0));
        }
    }
}
