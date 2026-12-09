//! Test tool.
//!   probe render <model.pmx> <out.png> [size] [yaw] [pitch]   render through the core
//!   probe thumb  <model.pmx> <out.png> [size]                 (Windows) ask the shell for the thumbnail, like Explorer does
//!   probe mats   <model.pmx>                                  list materials (alpha, double-sided, faces, name, texture)
//! Prints the elapsed milliseconds on stdout.
use std::{env, path::Path, time::Instant};

fn main() {
    let a: Vec<String> = env::args().collect();
    if a.len() < 3 || (a.len() < 4 && a[1] != "mats") {
        eprintln!("usage: probe render|thumb <model.pmx> <out.png> [size] [yaw] [pitch]");
        std::process::exit(2);
    }
    let size: usize = a.get(4).and_then(|s| s.parse().ok()).unwrap_or(512);
    match a[1].as_str() {
        "render" => render(&a, size),
        "mats" => mats(&a[2]),
        #[cfg(windows)]
        "thumb" => win::thumb(&a[2], &a[3], size),
        #[cfg(windows)]
        "preview" => win::preview(&a[2], &a[3]),
        _ => {
            eprintln!("unknown command");
            std::process::exit(2);
        }
    }
}

fn render(a: &[String], size: usize) {
    let mut view = pmx_core::View::default();
    let yaw_arg: Option<f32> = a.get(5).and_then(|s| s.parse().ok());
    view.pitch = a.get(6).and_then(|s| s.parse().ok()).unwrap_or(0.0);
    if let Some(m) = a.get(7).and_then(|s| s.parse::<usize>().ok()) {
        view.mode = pmx_core::Mode::ALL[m.min(5)];
        view.background = Some([0.93, 0.93, 0.93]);
    }
    let t = Instant::now();
    let scene = match pmx_core::open(Path::new(&a[2])) {
        Ok(s) => s,
        Err(e) => {
            eprintln!("error: {e}");
            std::process::exit(1);
        }
    };
    match yaw_arg {
        Some(y) => view.yaw = y,
        None => {
            let t = scene.thumbnail_view();
            (view.yaw, view.roll) = (t.yaw, t.roll);
        }
    }
    let t_load = t.elapsed().as_millis();
    let px = scene.render(size, size, &view);
    if env::var("PMX_TIMING").is_ok() {
        eprintln!("load {t_load} ms, render {} ms", t.elapsed().as_millis() - t_load);
    }
    let ms = t.elapsed().as_millis();
    image::save_buffer(&a[3], &px, size as u32, size as u32, image::ColorType::Rgba8).expect("write png");
    for m in &scene.missing {
        eprintln!("missing texture: {m}");
    }
    println!("{ms}");
}

#[cfg(windows)]
mod win {
    /// Hosts the registered preview handler the way Explorer's preview pane does (stream init, child window),
    /// then drags and scrolls inside it. Saves start.png, rotate.png, zoom.png into `outdir`.
    pub fn preview(model: &str, outdir: &str) {
        use windows::core::{w, Interface, GUID, HSTRING};
        use windows::Win32::Foundation::*;
        use windows::Win32::System::Com::*;
        use windows::Win32::System::Ole::IOleWindow;
        use windows::Win32::UI::Shell::PropertiesSystem::IInitializeWithStream;
        use windows::Win32::UI::Shell::{IPreviewHandler, SHCreateStreamOnFileEx};
        use windows::Win32::UI::WindowsAndMessaging::*;
        let out = std::path::PathBuf::from(outdir);
        let _ = std::fs::create_dir_all(&out);
        unsafe {
            CoInitializeEx(None, COINIT_APARTMENTTHREADED).ok().unwrap();
            let clsid = GUID::from_u128(0x6d1f3a52_8b7e_4c1d_9a0f_2e5b7c3d4f62);
            let ph: IPreviewHandler = match CoCreateInstance(&clsid, None, CLSCTX_INPROC_SERVER) {
                Ok(p) => p,
                Err(e) => {
                    eprintln!("error: preview handler not registered: {e}");
                    std::process::exit(1);
                }
            };
            let stream = SHCreateStreamOnFileEx(&HSTRING::from(model), STGM_READ.0 | STGM_SHARE_DENY_WRITE.0, 0, false, None).unwrap();
            ph.cast::<IInitializeWithStream>().unwrap().Initialize(&stream, STGM_READ.0).unwrap();
            let host = CreateWindowExW(Default::default(), w!("STATIC"), w!("preview host"), WS_OVERLAPPEDWINDOW | WS_VISIBLE, 40, 40, 620, 760, None, None, None, None).unwrap();
            let mut rc = RECT::default();
            let _ = GetClientRect(host, &mut rc);
            ph.SetWindow(host, &rc).unwrap();
            ph.DoPreview().unwrap();
            let view = ph.cast::<IOleWindow>().unwrap().GetWindow().unwrap();
            let pump = |ms: u64| {
                let end = std::time::Instant::now() + std::time::Duration::from_millis(ms);
                while std::time::Instant::now() < end {
                    let mut msg = MSG::default();
                    while PeekMessageW(&mut msg, None, 0, 0, PM_REMOVE).as_bool() {
                        let _ = TranslateMessage(&msg);
                        DispatchMessageW(&msg);
                    }
                    std::thread::sleep(std::time::Duration::from_millis(15));
                }
            };
            pump(4000);
            grab(view, &out.join("start.png"));
            let at = |x: i32, y: i32| LPARAM(((y as isize & 0xffff) << 16) | (x as isize & 0xffff));
            let _ = SendMessageW(view, WM_LBUTTONDOWN, WPARAM(1), at(200, 300));
            for k in 1..=8 {
                let _ = SendMessageW(view, WM_MOUSEMOVE, WPARAM(1), at(200 + k * 20, 300));
            }
            let _ = SendMessageW(view, WM_LBUTTONUP, WPARAM(0), at(360, 300));
            pump(1200);
            grab(view, &out.join("rotate.png"));
            for _ in 0..3 {
                let _ = SendMessageW(view, WM_MOUSEWHEEL, WPARAM(120 << 16), at(200, 300));
            }
            pump(1200);
            grab(view, &out.join("zoom.png"));
            let _ = ph.Unload();
            let _ = DestroyWindow(host);
            let _ = view.0;
            let _ = ph.as_raw();
        }
        println!("ok");
    }

    fn grab(v: windows::Win32::Foundation::HWND, path: &std::path::Path) {
        use windows::Win32::Foundation::RECT;
        use windows::Win32::Graphics::Gdi::*;
        use windows::Win32::UI::WindowsAndMessaging::GetClientRect;
        unsafe {
            let mut rc = RECT::default();
            let _ = GetClientRect(v, &mut rc);
            let (w, h) = (rc.right, rc.bottom);
            let wdc = GetDC(v);
            let mdc = CreateCompatibleDC(wdc);
            let bmp = CreateCompatibleBitmap(wdc, w, h);
            let old = SelectObject(mdc, bmp);
            let _ = BitBlt(mdc, 0, 0, w, h, wdc, 0, 0, SRCCOPY);
            let mut bmi = BITMAPINFO::default();
            bmi.bmiHeader = BITMAPINFOHEADER { biSize: std::mem::size_of::<BITMAPINFOHEADER>() as u32, biWidth: w, biHeight: -h, biPlanes: 1, biBitCount: 32, biCompression: BI_RGB.0, ..Default::default() };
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

    use std::time::Instant;
    use windows::core::{HSTRING, Interface};
    use windows::Win32::Foundation::SIZE;
    use windows::Win32::Graphics::Gdi::*;
    use windows::Win32::System::Com::*;
    use windows::Win32::UI::Shell::*;

    pub fn thumb(model: &str, out: &str, size: usize) {
        unsafe {
            CoInitializeEx(None, COINIT_APARTMENTTHREADED).ok().unwrap();
            let t = Instant::now();
            let item: IShellItemImageFactory = match SHCreateItemFromParsingName(&HSTRING::from(model), None) {
                Ok(i) => i,
                Err(e) => {
                    eprintln!("error: {e}");
                    std::process::exit(1);
                }
            };
            let s = SIZE { cx: size as i32, cy: size as i32 };
            let hbmp = match item.GetImage(s, SIIGBF_THUMBNAILONLY | SIIGBF_BIGGERSIZEOK) {
                Ok(h) => h,
                Err(e) => {
                    eprintln!("error: no thumbnail: {e}");
                    std::process::exit(1);
                }
            };
            let ms = t.elapsed().as_millis();
            let mut bm = BITMAP::default();
            GetObjectW(hbmp, std::mem::size_of::<BITMAP>() as i32, Some(&mut bm as *mut _ as *mut _));
            let (w, h) = (bm.bmWidth as usize, bm.bmHeight as usize);
            let mut bmi = BITMAPINFO::default();
            bmi.bmiHeader = BITMAPINFOHEADER {
                biSize: std::mem::size_of::<BITMAPINFOHEADER>() as u32,
                biWidth: w as i32,
                biHeight: -(h as i32),
                biPlanes: 1,
                biBitCount: 32,
                biCompression: BI_RGB.0,
                ..Default::default()
            };
            let mut buf = vec![0u8; w * h * 4];
            let dc = GetDC(None);
            GetDIBits(dc, hbmp, 0, h as u32, Some(buf.as_mut_ptr() as *mut _), &mut bmi, DIB_RGB_COLORS);
            ReleaseDC(None, dc);
            let _ = DeleteObject(hbmp);
            for p in buf.chunks_exact_mut(4) {
                p.swap(0, 2);
            }
            image::save_buffer(out, &buf, w as u32, h as u32, image::ColorType::Rgba8).expect("write png");
            let _ = item.as_raw();
            println!("{ms}");
        }
    }
}

/// Lists materials: index, diffuse alpha, double-sided, texture file, face count
fn mats(path: &str) {
    let data = std::fs::read(path).expect("read");
    let m = pmx_core::pmx::parse(&data).expect("parse");
    for (i, x) in m.materials.iter().enumerate() {
        let tex = if x.texture >= 0 { m.textures.get(x.texture as usize).cloned().unwrap_or_default() } else { String::new() };
        let sph = if x.sphere >= 0 { m.textures.get(x.sphere as usize).cloned().unwrap_or_default() } else { String::new() };
        println!("{i}\t{:.2}\t{}\t{}\t{}\t{}\tdiffuse={:.2?} ambient={:.2?} sphere={}:{} toon={}/{} {}", x.diffuse[3], x.double_sided as u8, x.index_count / 3, x.name, tex, &x.diffuse[..3], x.ambient, x.sphere_mode, sph, x.toon, x.shared_toon, if x.toon >= 0 { m.textures.get(x.toon as usize).cloned().unwrap_or_default() } else { String::new() });
    }
}
