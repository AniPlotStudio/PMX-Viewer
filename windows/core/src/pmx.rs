//! PMX 2.0/2.1 reader: mesh, materials and texture paths (no bones or physics).
//! Mirrors macos/Shared/PMXLoader.swift so both platforms read files the same way.

use std::fmt;

#[derive(Debug)]
pub enum PmxError {
    NotPmx,
    Truncated,
    Invalid,
    Io(std::io::Error),
}

impl fmt::Display for PmxError {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        match self {
            PmxError::NotPmx => write!(f, "not a PMX file"),
            PmxError::Truncated => write!(f, "file is truncated"),
            PmxError::Invalid => write!(f, "file is corrupt"),
            PmxError::Io(e) => write!(f, "{e}"),
        }
    }
}

impl std::error::Error for PmxError {}

impl From<std::io::Error> for PmxError {
    fn from(e: std::io::Error) -> Self {
        PmxError::Io(e)
    }
}

#[derive(Clone, Debug)]
pub struct Material {
    pub name: String,
    pub diffuse: [f32; 4],
    pub ambient: [f32; 3],
    pub double_sided: bool,
    pub texture: i32,
    /// Sphere map: 0 none, 1 multiply, 2 add, 3 sub-texture
    pub sphere: i32,
    pub sphere_mode: u8,
    /// Shared toon 0–9, or -1 when the model has its own toon texture
    pub shared_toon: i32,
    pub toon: i32,
    pub index_count: usize,
}

#[derive(Clone, Debug, Default)]
pub struct Model {
    pub name: String,
    pub name_en: String,
    /// Right-handed: z is flipped from MMD's left-handed coordinates
    pub positions: Vec<[f32; 3]>,
    pub normals: Vec<[f32; 3]>,
    pub uvs: Vec<[f32; 2]>,
    /// Triangles, winding already reversed to match the flipped z
    pub indices: Vec<u32>,
    pub textures: Vec<String>,
    pub materials: Vec<Material>,
}

struct Reader<'a> {
    d: &'a [u8],
    o: usize,
    utf16: bool,
}

impl<'a> Reader<'a> {
    fn bytes(&mut self, n: usize) -> Result<&'a [u8], PmxError> {
        let end = self.o.checked_add(n).ok_or(PmxError::Truncated)?;
        if end > self.d.len() {
            return Err(PmxError::Truncated);
        }
        let s = &self.d[self.o..end];
        self.o = end;
        Ok(s)
    }
    fn skip(&mut self, n: usize) -> Result<(), PmxError> {
        self.bytes(n).map(|_| ())
    }
    fn remaining(&self) -> usize {
        self.d.len() - self.o
    }
    fn u8(&mut self) -> Result<u8, PmxError> {
        Ok(self.bytes(1)?[0])
    }
    fn i32(&mut self) -> Result<i32, PmxError> {
        Ok(i32::from_le_bytes(self.bytes(4)?.try_into().unwrap()))
    }
    fn f32(&mut self) -> Result<f32, PmxError> {
        Ok(f32::from_le_bytes(self.bytes(4)?.try_into().unwrap()))
    }
    fn vec<const N: usize>(&mut self) -> Result<[f32; N], PmxError> {
        let mut v = [0f32; N];
        for x in v.iter_mut() {
            *x = self.f32()?;
        }
        Ok(v)
    }
    /// A count; negative, or larger than the remaining bytes allow, marks the file as corrupt
    fn count(&mut self, min_size: usize) -> Result<usize, PmxError> {
        let n = self.i32()?;
        if n < 0 || n as usize > self.remaining() / min_size.max(1) {
            return Err(PmxError::Invalid);
        }
        Ok(n as usize)
    }
    fn text(&mut self) -> Result<String, PmxError> {
        let n = self.i32()?;
        if n < 0 {
            return Err(PmxError::Invalid);
        }
        let b = self.bytes(n as usize)?;
        Ok(if self.utf16 {
            let u: Vec<u16> = b.chunks_exact(2).map(|c| u16::from_le_bytes([c[0], c[1]])).collect();
            String::from_utf16_lossy(&u)
        } else {
            String::from_utf8_lossy(b).into_owned()
        })
    }
    /// Vertex index: unsigned for 1 and 2 bytes, signed for 4 bytes
    fn vertex_index(&mut self, size: usize) -> Result<u32, PmxError> {
        Ok(match size {
            1 => self.u8()? as u32,
            2 => u16::from_le_bytes(self.bytes(2)?.try_into().unwrap()) as u32,
            _ => self.i32()? as u32,
        })
    }
    /// Other indices: signed, -1 means none
    fn signed_index(&mut self, size: usize) -> Result<i32, PmxError> {
        Ok(match size {
            1 => self.u8()? as i8 as i32,
            2 => i16::from_le_bytes(self.bytes(2)?.try_into().unwrap()) as i32,
            _ => self.i32()?,
        })
    }
}

pub fn parse(data: &[u8]) -> Result<Model, PmxError> {
    let mut r = Reader { d: data, o: 0, utf16: true };
    if r.bytes(4)? != b"PMX " {
        return Err(PmxError::NotPmx);
    }
    r.f32()?;
    let gc = r.u8()? as usize;
    let mut g = vec![0usize; gc.max(8)];
    for x in g.iter_mut().take(gc) {
        *x = r.u8()? as usize;
    }
    r.utf16 = g[0] == 0;
    let (add_vec4, v_size, t_size, bone_size) = (g[1], g[2], g[3], g[5]);
    let ok = |s: usize| matches!(s, 1 | 2 | 4);
    if !ok(v_size) || !ok(t_size) || !ok(bone_size) || add_vec4 > 4 {
        return Err(PmxError::Invalid);
    }
    let mut m = Model { name: r.text()?, name_en: r.text()?, ..Default::default() };
    r.text()?;
    r.text()?;

    let vc = r.count(32 + 1 + bone_size + 4)?;
    m.positions.reserve(vc);
    m.normals.reserve(vc);
    m.uvs.reserve(vc);
    for _ in 0..vc {
        let p: [f32; 3] = r.vec()?;
        let n: [f32; 3] = r.vec()?;
        let uv: [f32; 2] = r.vec()?;
        m.positions.push([p[0], p[1], -p[2]]);
        m.normals.push([n[0], n[1], -n[2]]);
        m.uvs.push(uv);
        r.skip(16 * add_vec4)?;
        match r.u8()? {
            0 => r.skip(bone_size)?,
            1 => r.skip(bone_size * 2 + 4)?,
            2 | 4 => r.skip(bone_size * 4 + 16)?,
            3 => r.skip(bone_size * 2 + 4 + 36)?,
            _ => return Err(PmxError::Truncated),
        }
        r.skip(4)?;
    }

    let ic = r.count(v_size)?;
    m.indices.reserve(ic);
    let mut tri = [0u32; 3];
    for i in 0..ic {
        let v = r.vertex_index(v_size)?;
        if v as usize >= vc {
            return Err(PmxError::Invalid);
        }
        tri[i % 3] = v;
        if i % 3 == 2 {
            m.indices.extend_from_slice(&[tri[0], tri[2], tri[1]]);
        }
    }

    // Textures and materials: a file cut off here still has usable geometry, so keep what was read
    let mut tex_out = Vec::new();
    let mut mat_out = Vec::new();
    let tail = read_tail(&mut r, t_size, &mut tex_out, &mut mat_out);
    m.textures = tex_out;
    m.materials = mat_out;
    if tail.is_err() || m.materials.is_empty() {
        let used: usize = m.materials.iter().map(|x| x.index_count).sum();
        if used < m.indices.len() {
            // Whatever faces no material covers get a plain gray one
            m.materials.push(Material {
                name: String::new(),
                diffuse: [0.8, 0.8, 0.8, 1.0],
                ambient: [0.4, 0.4, 0.4],
                double_sided: true,
                texture: -1,
                sphere: -1,
                sphere_mode: 0,
                shared_toon: -1,
                toon: -1,
                index_count: m.indices.len() - used,
            });
        }
    }
    Ok(m)
}

fn read_tail(r: &mut Reader, t_size: usize, textures: &mut Vec<String>, materials: &mut Vec<Material>) -> Result<(), PmxError> {
    let tc = r.count(4)?;
    for _ in 0..tc {
        textures.push(r.text()?);
    }

    let mc = r.count(8 + 16 + 28 + 1 + 20 + t_size * 2 + 2 + 4 + 4)?;
    for _ in 0..mc {
        let name = r.text()?;
        r.text()?;
        let diffuse: [f32; 4] = r.vec()?;
        r.skip(12 + 4)?;
        let ambient: [f32; 3] = r.vec()?;
        let flags = r.u8()?;
        r.skip(16 + 4)?;
        let texture = r.signed_index(t_size)?;
        let sphere = r.signed_index(t_size)?;
        let sphere_mode = r.u8()?;
        let (mut shared_toon, mut toon) = (-1, -1);
        if r.u8()? == 0 {
            toon = r.signed_index(t_size)?;
        } else {
            shared_toon = r.u8()? as i32;
        }
        r.text()?;
        let count = r.i32()?;
        if count < 0 {
            return Err(PmxError::Invalid);
        }
        materials.push(Material {
            name,
            diffuse,
            ambient,
            double_sided: flags & 1 != 0,
            texture,
            sphere,
            sphere_mode,
            shared_toon,
            toon,
            index_count: count as usize,
        });
    }
    Ok(())
}
