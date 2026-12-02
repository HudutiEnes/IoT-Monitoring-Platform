pub fn acceleration_magnitude(ax: f64, ay: f64, az: f64) -> Option<f64> {
    if ax.is_nan() || ay.is_nan() || az.is_nan() {
        return None;
    }
    Some((ax * ax + ay * ay + az * az).sqrt())
}
