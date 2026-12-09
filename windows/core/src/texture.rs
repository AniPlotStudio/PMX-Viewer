//! Texture lookup and decoding. PMX paths use backslashes and their case may not match the disk.

use std::path::{Path, PathBuf};

pub struct Texture {
    pub w: usize,
    pub h: usize,
    /// Straight RGBA8
    pub px: Vec<[u8; 4]>,
    pub has_alpha: bool,
}

impl Texture {
    pub fn solid(c: [f32; 4]) -> Texture {
        Texture { w: 1, h: 1, px: vec![c.map(|x| (x.clamp(0.0, 1.0) * 255.0 + 0.5) as u8)], has_alpha: c[3] < 1.0 }
    }

    /// Bilinear sample with repeat wrapping; (0,0) is the top-left of the image
    pub fn sample(&self, u: f32, v: f32) -> [f32; 4] {
        let x = u * self.w as f32 - 0.5;
        let y = v * self.h as f32 - 0.5;
        let (x0, y0) = (x.floor(), y.floor());
        let (fx, fy) = (x - x0, y - y0);
        let wrap = |i: f32, n: usize| (i as i64).rem_euclid(n as i64) as usize;
        let (xa, xb) = (wrap(x0, self.w), wrap(x0 + 1.0, self.w));
        let (ya, yb) = (wrap(y0, self.h), wrap(y0 + 1.0, self.h));
        let p = |x: usize, y: usize| self.px[y * self.w + x];
        let (a, b, c, d) = (p(xa, ya), p(xb, ya), p(xa, yb), p(xb, yb));
        let mut o = [0f32; 4];
        for i in 0..4 {
            let top = a[i] as f32 + (b[i] as f32 - a[i] as f32) * fx;
            let bot = c[i] as f32 + (d[i] as f32 - c[i] as f32) * fx;
            o[i] = (top + (bot - top) * fy) * (1.0 / 255.0);
        }
        o
    }

    /// Clamp-to-edge sample, used for toon and sphere maps
    pub fn sample_clamp(&self, u: f32, v: f32) -> [f32; 4] {
        self.sample(u.clamp(0.5 / self.w as f32, 1.0 - 0.5 / self.w as f32), v.clamp(0.5 / self.h as f32, 1.0 - 0.5 / self.h as f32))
    }
}

/// Finds a texture next to the model. Looks up at most two parent folders, never further.
pub fn resolve(relative: &str, base: &Path) -> Option<PathBuf> {
    let parts: Vec<&str> = relative.split(['\\', '/']).filter(|p| !p.is_empty() && *p != ".").collect();
    if parts.iter().filter(|p| **p == "..").count() > 2 {
        return None;
    }
    let mut cur = base.to_path_buf();
    for part in parts {
        if part == ".." {
            cur.pop();
            continue;
        }
        let direct = cur.join(part);
        if direct.exists() {
            cur = direct;
            continue;
        }
        let low = part.to_lowercase();
        let found = std::fs::read_dir(&cur).ok()?.flatten().find(|e| e.file_name().to_string_lossy().to_lowercase() == low)?;
        cur = found.path();
    }
    cur.is_file().then_some(cur)
}

pub fn load(path: &Path) -> Option<Texture> {
    let bytes = std::fs::read(path).ok()?;
    // Most formats are recognised from their first bytes; TGA has no signature, so fall back to the extension, then TGA
    let img = image::load_from_memory(&bytes)
        .or_else(|e| match path.extension().and_then(|x| image::ImageFormat::from_extension(x)) {
            Some(f) => image::load_from_memory_with_format(&bytes, f),
            None => Err(e),
        })
        .or_else(|_| image::load_from_memory_with_format(&bytes, image::ImageFormat::Tga))
        .ok()?
        .to_rgba8();
    let (w, h) = (img.width() as usize, img.height() as usize);
    if w == 0 || h == 0 {
        return None;
    }
    let px: Vec<[u8; 4]> = img.pixels().map(|p| p.0).collect();
    let has_alpha = px.iter().any(|p| p[3] < 255);
    Some(Texture { w, h, px, has_alpha })
}

/// MMD's shared toon images cannot be redistributed: a close substitute, bright on top fading into a slightly cool shadow
pub fn shared_toon() -> Texture {
    let h = 64;
    let px = (0..h)
        .map(|y| {
            let t = y as f32 / (h - 1) as f32;
            let k = ((t - 0.42) / 0.16).clamp(0.0, 1.0);
            let s = k * k * (3.0 - 2.0 * k);
            [1.0 - s * 0.20, 1.0 - s * 0.22, 1.0 - s * 0.16, 1.0f32].map(|x| (x * 255.0 + 0.5) as u8)
        })
        .collect();
    Texture { w: 1, h, px, has_alpha: false }
}
