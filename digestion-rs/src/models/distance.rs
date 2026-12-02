/// One distance sensor sample.
///
/// `distance_mm` is measured in millimeters (mm).
#[derive(Debug, Clone, Copy)]
pub struct DistanceSample {
    pub distance_mm: f64,
}
