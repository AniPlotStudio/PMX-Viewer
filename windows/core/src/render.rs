//! Software rasterizer. Same look as the macOS build: toon shading from a light fixed to the camera's
//! upper-left front, sphere maps, alpha textures, full-body front framing with a 30° field of view.

use crate::pmx::Model;
use crate::texture::{self, Texture};
use std::path::Path;

type V3 = [f32; 3];

fn sub(a: V3, b: V3) -> V3 {
    [a[0] - b[0], a[1] - b[1], a[2] - b[2]]
}
fn dot(a: V3, b: V3) -> f32 {
    a[0] * b[0] + a[1] * b[1] + a[2] * b[2]
}
fn cross(a: V3, b: V3) -> V3 {
    [a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0]]
}
fn norm(a: V3) -> V3 {
    let l = dot(a, a).sqrt().max(1e-12);
    [a[0] / l, a[1] / l, a[2] / l]
}

/// How to look at the model. Defaults give the full-body front view used for thumbnails.
#[derive(Clone, Debug)]
pub struct View {
    /// Orbit around the model, in degrees: yaw turns left/right, pitch tilts up/down
    pub yaw: f32,
    pub pitch: f32,
    /// Turns the picture in the frame, in degrees (thumbnails lay long props corner to corner)
    pub roll: f32,
    /// 1 = full body in frame; larger values move closer
    pub zoom: f32,
    /// Pan in units of the model height
    pub pan: [f32; 2],
    /// None = transparent background
    pub background: Option<[f32; 3]>,
    pub mode: Mode,
    /// 2 = smooth edges (thumbnails, still frames); 1 = fast (while dragging)
    pub supersample: usize,
    /// Indices of drawable materials to hide
    pub hidden: Vec<usize>,
}

/// The six display modes of the macOS app
#[derive(Clone, Copy, Debug, PartialEq, Eq, Default)]
pub enum Mode {
    #[default]
    Textured,
    Unlit,
    Clay,
    TexturedWire,
    Wireframe,
    Normals,
}

impl Mode {
    pub const ALL: [Mode; 6] = [Mode::Textured, Mode::Unlit, Mode::Clay, Mode::TexturedWire, Mode::Wireframe, Mode::Normals];
}

impl Default for View {
    fn default() -> Self {
        View { yaw: 0.0, pitch: 0.0, roll: 0.0, zoom: 1.0, pan: [0.0, 0.0], background: None, mode: Mode::Textured, supersample: 2, hidden: Vec::new() }
    }
}

struct Mat {
    tex: Option<usize>,
    color: [f32; 3],
    factor: [f32; 3],
    alpha: f32,
    double_sided: bool,
    toon: usize,
    sphere: Option<usize>,
    sphere_mode: u8,
    start: usize,
    end: usize,
}

/// A model with its textures loaded, ready to render from any view
pub struct Scene {
    model: Model,
    textures: Vec<Texture>,
    mats: Vec<Mat>,
    center: V3,
    height: f32,
    lo: V3,
    hi: V3,
    /// Texture paths the model asks for but that are not on disk
    pub missing: Vec<String>,
}

impl Scene {
    pub fn new(model: Model, base: &Path) -> Scene {
        // Decode every texture the materials use, in parallel (big PNGs dominate load time)
        let mut wanted = vec![false; model.textures.len()];
        for m in &model.materials {
            for (i, use_it) in [(m.texture, true), (m.toon, true), (m.sphere, m.sphere_mode > 0)] {
                if use_it && i >= 0 && (i as usize) < wanted.len() {
                    wanted[i as usize] = true;
                }
            }
        }
        let jobs: Vec<usize> = (0..wanted.len()).filter(|&i| wanted[i]).collect();
        let next = std::sync::atomic::AtomicUsize::new(0);
        let slots: Vec<std::sync::Mutex<Option<Texture>>> = jobs.iter().map(|_| std::sync::Mutex::new(None)).collect();
        let threads = std::thread::available_parallelism().map(|n| n.get()).unwrap_or(4).min(jobs.len().max(1));
        std::thread::scope(|s| {
            for _ in 0..threads {
                s.spawn(|| loop {
                    let k = next.fetch_add(1, std::sync::atomic::Ordering::Relaxed);
                    if k >= jobs.len() {
                        break;
                    }
                    let t = texture::resolve(&model.textures[jobs[k]], base).and_then(|p| texture::load(&p));
                    *slots[k].lock().unwrap() = t;
                });
            }
        });
        let mut textures = vec![texture::shared_toon()];
        let mut slot_of: Vec<Option<usize>> = vec![None; model.textures.len()];
        for (k, slot) in slots.into_iter().enumerate() {
            if let Some(t) = slot.into_inner().unwrap() {
                textures.push(t);
                slot_of[jobs[k]] = Some(textures.len() - 1);
            }
        }
        let mut missing = Vec::new();
        let get = |i: i32, report: bool, missing: &mut Vec<String>| -> Option<usize> {
            if i < 0 || i as usize >= model.textures.len() {
                return None;
            }
            let r = slot_of[i as usize];
            if report && r.is_none() && !missing.contains(&model.textures[i as usize]) {
                missing.push(model.textures[i as usize].clone());
            }
            r
        };
        let mut mats = Vec::new();
        let mut start = 0usize;
        for m in &model.materials {
            let end = (start + m.index_count).min(model.indices.len());
            let s = start;
            start = end;
            if m.diffuse[3] < 0.01 || end <= s {
                continue;
            }
            // MMD-like: color = texture × (ambient + diffuse × light) × toon (+/×) sphere
            let lit = [0, 1, 2].map(|k| (m.ambient[k] + m.diffuse[k] * 0.6).clamp(0.0, 1.0));
            let tex = get(m.texture, true, &mut missing);
            let (color, factor) = if tex.is_some() { ([1.0; 3], lit) } else { (lit, [1.0; 3]) };
            let toon = get(m.toon, false, &mut missing).unwrap_or(0);
            let sphere = if m.sphere_mode > 0 { get(m.sphere, false, &mut missing) } else { None };
            mats.push(Mat {
                tex,
                color,
                factor,
                alpha: m.diffuse[3],
                double_sided: m.double_sided,
                toon,
                sphere,
                sphere_mode: if sphere.is_some() { m.sphere_mode } else { 0 },
                start: s,
                end,
            });
        }
        // Frame only what is drawn: stray vertices no visible face uses would otherwise shrink the model to a dot
        let (mut lo, mut hi) = ([f32::MAX; 3], [f32::MIN; 3]);
        for mat in &mats {
            for &i in &model.indices[mat.start..mat.end] {
                let p = model.positions[i as usize];
                for k in 0..3 {
                    lo[k] = lo[k].min(p[k]);
                    hi[k] = hi[k].max(p[k]);
                }
            }
        }
        if lo[0] > hi[0] {
            lo = [0.0; 3];
            hi = [0.0; 3];
        }
        let center = [(lo[0] + hi[0]) / 2.0, (lo[1] + hi[1]) / 2.0, (lo[2] + hi[2]) / 2.0];
        let height = (hi[1] - lo[1]).max(hi[0] - lo[0]).max(0.001);
        Scene { model, textures, mats, center, height, lo, hi, missing }
    }

    /// Starting angle: front view, or a side view for long props that point at the camera (lances, guns)
    pub fn best_yaw(&self) -> f32 {
        let d = [self.hi[0] - self.lo[0], self.hi[1] - self.lo[1], self.hi[2] - self.lo[2]];
        if d[2] > 1.5 * d[0].max(d[1]) {
            90.0
        } else {
            0.0
        }
    }

    /// Width and height of the box as seen from the starting angle
    fn start_extent(&self) -> (f32, f32) {
        let fy = self.best_yaw().to_radians();
        let d = [self.hi[0] - self.lo[0], self.hi[1] - self.lo[1], self.hi[2] - self.lo[2]];
        (d[0] * fy.cos().abs() + d[2] * fy.sin().abs(), d[1])
    }

    /// The view used for thumbnails: the starting angle, and props much wider than tall (lances, guns)
    /// turned 45° so they run corner to corner and fill more of the square icon
    pub fn thumbnail_view(&self) -> View {
        let (w, h) = self.start_extent();
        View { yaw: self.best_yaw(), roll: if w > 3.0 * h { -45.0 } else { 0.0 }, ..Default::default() }
    }

    pub fn model(&self) -> &Model {
        &self.model
    }

    /// Renders straight RGBA8, `w`×`h`
    pub fn render(&self, w: usize, h: usize, view: &View) -> Vec<u8> {
        let ss = view.supersample.clamp(1, 3);
        let (bw, bh) = (w * ss, h * ss);
        let bg = view.background.map(|b| [b[0], b[1], b[2], 1.0]).unwrap_or([0.0; 4]);
        let mut color = vec![bg; bw * bh];
        let mut depth = vec![f32::INFINITY; bw * bh];

        // Camera: orbit around the box center at the full-body distance
        let fov = 30f32.to_radians();
        let tan_v = (fov / 2.0).tan();
        let (yaw, pitch) = (view.yaw.to_radians(), view.pitch.to_radians().clamp(-1.55, 1.55));
        let dir = [yaw.sin() * pitch.cos(), pitch.sin(), yaw.cos() * pitch.cos()];
        let fwd = norm([-dir[0], -dir[1], -dir[2]]);
        let right0 = norm(cross(fwd, [0.0, 1.0, 0.0]));
        let up0 = cross(right0, fwd);
        let (rs, rc) = view.roll.to_radians().sin_cos();
        let right = [0, 1, 2].map(|k| right0[k] * rc + up0[k] * rs);
        let up = [0, 1, 2].map(|k| up0[k] * rc - right0[k] * rs);
        // Framing is fixed per model (it does not pulse while orbiting): fit the box as seen from the starting angle.
        // For the usual front start this is exactly the macOS framing (height = max(dy, dx), camera = front face + distance).
        let fy = self.best_yaw().to_radians();
        let (fdir, fright) = ([fy.sin(), 0.0, fy.cos()], [fy.cos(), 0.0, -fy.sin()]);
        let (mut ext, mut reach) = (0f32, 0f32);
        for c in 0..8 {
            let p = [if c & 1 == 0 { self.lo[0] } else { self.hi[0] }, if c & 2 == 0 { self.lo[1] } else { self.hi[1] }, if c & 4 == 0 { self.lo[2] } else { self.hi[2] }];
            let d = sub(p, self.center);
            let (x, y) = (dot(d, fright), d[1]);
            ext = ext.max((x * rc + y * rs).abs() * 2.0).max((y * rc - x * rs).abs() * 2.0);
            reach = reach.max(dot(d, fdir));
        }
        let (frame_h, front) = (ext.max(0.001), reach);
        let dist0 = frame_h / (2.0 * tan_v) * 1.1;
        let dist = (front + dist0) / view.zoom.max(0.01);
        let target = [0, 1, 2].map(|k| self.center[k] - right[k] * view.pan[0] * self.height + up[k] * view.pan[1] * self.height);
        let eye = [0, 1, 2].map(|k| target[k] + dir[k] * dist);
        let near = (dist * 0.01).max(1e-4);
        let aspect = w as f32 / h as f32;

        let m = &self.model;
        let to_view = |p: &V3| {
            let d = sub(*p, eye);
            [dot(d, right), dot(d, up), -dot(d, fwd)]
        };
        let vs: Vec<V3> = m.positions.iter().map(to_view).collect();
        let ns: Vec<V3> = m.normals.iter().map(|n| [dot(*n, right), dot(*n, up), -dot(*n, fwd)]).collect();
        let proj = |p: V3| {
            let iz = 1.0 / -p[2];
            [(p[0] * iz / (tan_v * aspect) * 0.5 + 0.5) * bw as f32, (0.5 - p[1] * iz / tan_v * 0.5) * bh as f32, iz]
        };

        // Triangle setup once, shared by all bands
        struct Tri {
            mat: usize,
            idx: [usize; 3],
            s: [[f32; 3]; 3],
            area: f32,
            y0: f32,
            y1: f32,
        }
        let mut tris = Vec::new();
        for (mi, mat) in self.mats.iter().enumerate() {
            if view.hidden.contains(&mi) {
                continue;
            }
            for t in m.indices[mat.start..mat.end].chunks_exact(3) {
                let idx = [t[0] as usize, t[1] as usize, t[2] as usize];
                let v = idx.map(|i| vs[i]);
                if v.iter().any(|p| -p[2] < near) {
                    continue;
                }
                let s = v.map(proj);
                let area = (s[1][0] - s[0][0]) * (s[2][1] - s[0][1]) - (s[2][0] - s[0][0]) * (s[1][1] - s[0][1]);
                let two_sided = mat.double_sided || view.mode == Mode::Wireframe;
                if area.abs() < 1e-9 || (!two_sided && area > 0.0) {
                    continue;
                }
                let y0 = s.iter().map(|p| p[1]).fold(f32::MAX, f32::min);
                let y1 = s.iter().map(|p| p[1]).fold(f32::MIN, f32::max);
                if y1 < 0.0 || y0 > bh as f32 {
                    continue;
                }
                tris.push(Tri { mat: mi, idx, s, area, y0, y1 });
            }
        }

        let light = norm([-0.3, 0.45, 0.85]);
        let dark_bg = view.background.map(|b| b[0] + b[1] + b[2] < 1.5).unwrap_or(false);
        let mode = view.mode;
        let threads = std::thread::available_parallelism().map(|n| n.get()).unwrap_or(4).clamp(1, 16);
        let rows_per = bh.div_ceil(threads).max(1);

        std::thread::scope(|scope| {
            for (band, (cband, dband)) in color.chunks_mut(rows_per * bw).zip(depth.chunks_mut(rows_per * bw)).enumerate() {
                let tris = &tris;
                let (vs, ns) = (&vs, &ns);
                scope.spawn(move || {
                    let by0 = band * rows_per;
                    let by1 = by0 + cband.len() / bw; // exclusive
                    let shade = |mat: &Mat, n: V3, u: f32, vv: f32| -> Option<[f32; 4]> {
                        let base = match self.mats_tex(mat) {
                            Some(t) => t.sample(u, vv),
                            None => [mat.color[0], mat.color[1], mat.color[2], 1.0],
                        };
                        let a = base[3] * mat.alpha;
                        if a < 1.0 / 255.0 {
                            return None;
                        }
                        let l = dot(n, light);
                        // Sphere maps also scale alpha (MMD's default shader: Color.a *= sphere.a), which is how
                        // glossy overlay layers such as Miku NT's sleeve sheen stay see-through
                        let mut sphere_a = 1.0;
                        let c = match mode {
                            // Like the macOS unlit mode: the texture color as is (untextured parts keep their material color)
                            Mode::Unlit => [base[0], base[1], base[2]],
                            Mode::Clay => {
                                let h = norm([light[0], light[1], light[2] + 1.0]);
                                let spec = dot(n, h).max(0.0).powf(24.0) * 0.15;
                                [0.78 * (0.42 + 0.58 * l.max(0.0)) + spec; 3]
                            }
                            Mode::Normals => [n[0] * 0.5 + 0.5, n[1] * 0.5 + 0.5, n[2] * 0.5 + 0.5],
                            _ => {
                                let tone = self.textures[mat.toon].sample_clamp(0.5, (0.5 - l * 0.5).clamp(0.0, 1.0));
                                let soft = 0.80 + (1.04 - 0.80) * (l * 0.5 + 0.5).clamp(0.0, 1.0);
                                let mut c = [0, 1, 2].map(|k| base[k] * mat.factor[k] * tone[k] * soft);
                                if let Some(sp) = mat.sphere.map(|i| &self.textures[i]) {
                                    let q = sp.sample_clamp(n[0] * 0.5 + 0.5, 0.5 - n[1] * 0.5);
                                    sphere_a = q[3];
                                    for k in 0..3 {
                                        c[k] = if mat.sphere_mode == 1 { c[k] * q[k] } else { c[k] + q[k] };
                                    }
                                }
                                c
                            }
                        };
                        let a = if matches!(mode, Mode::Clay | Mode::Normals) { 1.0 } else { a * sphere_a };
                        Some([c[0], c[1], c[2], a])
                    };
                    if mode != Mode::Wireframe {
                        for tr in tris.iter() {
                            if tr.y1 < by0 as f32 || tr.y0 >= by1 as f32 {
                                continue;
                            }
                            let mat = &self.mats[tr.mat];
                            let s = &tr.s;
                            let x0 = s.iter().map(|p| p[0]).fold(f32::MAX, f32::min).floor().max(0.0) as usize;
                            let x1 = (s.iter().map(|p| p[0]).fold(f32::MIN, f32::max).ceil() as i64).min(bw as i64 - 1);
                            let y0 = (tr.y0.floor().max(by0 as f32)) as usize;
                            let y1 = (tr.y1.ceil() as i64).min(by1 as i64 - 1);
                            if x1 < 0 || y1 < y0 as i64 {
                                continue;
                            }
                            let uv = tr.idx.map(|i| m.uvs[i]);
                            let nn = tr.idx.map(|i| ns[i]);
                            let flip = if tr.area > 0.0 { -1.0 } else { 1.0 };
                            for py in y0..=y1 as usize {
                                let cy = py as f32 + 0.5;
                                for px in x0..=x1 as usize {
                                    let cx = px as f32 + 0.5;
                                    let e = |a: usize, b: usize| (s[b][0] - s[a][0]) * (cy - s[a][1]) - (s[b][1] - s[a][1]) * (cx - s[a][0]);
                                    let (w0, w1, w2) = (e(1, 2) / tr.area, e(2, 0) / tr.area, e(0, 1) / tr.area);
                                    if w0 < 0.0 || w1 < 0.0 || w2 < 0.0 {
                                        continue;
                                    }
                                    let z = 1.0 / (w0 * s[0][2] + w1 * s[1][2] + w2 * s[2][2]);
                                    let o = (py - by0) * bw + px;
                                    // Less-or-equal like MMD and SceneKit: overlay layers that reuse the skin's vertices
                                    // (sheer stockings, tattoos, blush) sit at exactly the same depth and must still draw
                                    if z > dband[o] {
                                        continue;
                                    }
                                    let (p0, p1, p2) = (w0 * s[0][2] * z, w1 * s[1][2] * z, w2 * s[2][2] * z);
                                    let u = p0 * uv[0][0] + p1 * uv[1][0] + p2 * uv[2][0];
                                    let vv = p0 * uv[0][1] + p1 * uv[1][1] + p2 * uv[2][1];
                                    let n = norm([0, 1, 2].map(|k| (p0 * nn[0][k] + p1 * nn[1][k] + p2 * nn[2][k]) * flip));
                                    let Some(c) = shade(mat, n, u, vv) else { continue };
                                    let a = c[3];
                                    let dst = &mut cband[o];
                                    let out_a = a + dst[3] * (1.0 - a);
                                    for k in 0..3 {
                                        let cv = c[k].clamp(0.0, 1.0);
                                        dst[k] = if out_a > 0.0 { (cv * a + dst[k] * dst[3] * (1.0 - a)) / out_a } else { 0.0 };
                                    }
                                    dst[3] = out_a;
                                    if a > 0.5 {
                                        dband[o] = z;
                                    }
                                }
                            }
                        }
                    }
                    if matches!(mode, Mode::Wireframe | Mode::TexturedWire) {
                        let (lc, la) = match (mode, dark_bg) {
                            (Mode::Wireframe, true) => ([0.85; 3], 1.0),
                            (Mode::Wireframe, false) => ([0.2; 3], 1.0),
                            (_, true) => ([1.0; 3], 0.5),
                            (_, false) => ([0.0; 3], 0.55),
                        };
                        let depth_test = mode == Mode::TexturedWire;
                        for tr in tris.iter() {
                            if tr.y1 < by0 as f32 - 1.0 || tr.y0 > by1 as f32 + 1.0 {
                                continue;
                            }
                            for (a, b) in [(0, 1), (1, 2), (2, 0)] {
                                let (p, q) = (tr.s[a], tr.s[b]);
                                let steps = (q[0] - p[0]).abs().max((q[1] - p[1]).abs()).ceil().max(1.0) as usize;
                                for i in 0..=steps {
                                    let t = i as f32 / steps as f32;
                                    let x = p[0] + (q[0] - p[0]) * t;
                                    let y = p[1] + (q[1] - p[1]) * t;
                                    let (xi, yi) = (x as i64, y as i64);
                                    if xi < 0 || xi >= bw as i64 || yi < by0 as i64 || yi >= by1 as i64 {
                                        continue;
                                    }
                                    let o = (yi as usize - by0) * bw + xi as usize;
                                    if depth_test {
                                        let z = 1.0 / (p[2] + (q[2] - p[2]) * t);
                                        if z > dband[o] * 1.003 {
                                            continue;
                                        }
                                    }
                                    let dst = &mut cband[o];
                                    let out_a = la + dst[3] * (1.0 - la);
                                    for k in 0..3 {
                                        dst[k] = (lc[k] * la + dst[k] * dst[3] * (1.0 - la)) / out_a;
                                    }
                                    dst[3] = out_a;
                                }
                            }
                        }
                    }
                    let _ = vs;
                });
            }
        });

        // Downsample: average in premultiplied space so transparent edges stay clean
        let mut out = vec![0u8; w * h * 4];
        let n = (ss * ss) as f32;
        for y in 0..h {
            for x in 0..w {
                let mut acc = [0f32; 4];
                for sy in 0..ss {
                    for sx in 0..ss {
                        let p = color[(y * ss + sy) * bw + x * ss + sx];
                        for k in 0..3 {
                            acc[k] += p[k] * p[3];
                        }
                        acc[3] += p[3];
                    }
                }
                let a = acc[3] / n;
                let o = (y * w + x) * 4;
                for k in 0..3 {
                    out[o + k] = if a > 0.0 { (acc[k] / n / a * 255.0 + 0.5).min(255.0) as u8 } else { 0 };
                }
                out[o + 3] = (a * 255.0 + 0.5) as u8;
            }
        }
        out
    }

    fn mats_tex(&self, mat: &Mat) -> Option<&Texture> {
        mat.tex.map(|i| &self.textures[i])
    }

    /// Number of drawable materials (for show/hide lists)
    pub fn material_count(&self) -> usize {
        self.mats.len()
    }
}
