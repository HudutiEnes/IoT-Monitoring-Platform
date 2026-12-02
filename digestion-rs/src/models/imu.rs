/// One IMU sample.
///
/// Accelerometer values (`ax`, `ay`, `az`) are in meters per second squared (m/s²).
/// Gyroscope values (`gx`, `gy`, `gz`) are in radians per second (rad/s).
#[derive(Debug, Clone, Copy)]
pub struct ImuSample {
    pub ax: f64,
    pub ay: f64,
    pub az: f64,
    pub gx: f64,
    pub gy: f64,
    pub gz: f64,
}
