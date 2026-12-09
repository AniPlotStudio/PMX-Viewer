//! PMX Viewer core: reads PMX models and renders them in software, the same way on every platform.

pub mod pmx;
pub mod render;
pub mod texture;

pub use pmx::{Model, PmxError};
pub use render::{Mode, Scene, View};

use std::path::Path;

/// Loads a model and its textures from disk
pub fn open(path: &Path) -> Result<Scene, PmxError> {
    let data = std::fs::read(path)?;
    let model = pmx::parse(&data)?;
    let base = path.parent().unwrap_or(Path::new("."));
    Ok(Scene::new(model, base))
}

/// Loads a model from bytes; textures are looked up next to `base` when given (none otherwise)
pub fn open_bytes(data: &[u8], base: Option<&Path>) -> Result<Scene, PmxError> {
    let model = pmx::parse(data)?;
    Ok(Scene::new(model, base.unwrap_or(Path::new("\u{0}nonexistent"))))
}
