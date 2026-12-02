use chrono::{DateTime, Utc};

#[derive(Debug, Clone)]
pub struct MinuteDelta {
    pub device_id: String,
    pub minute: DateTime<Utc>,
    pub load_sum: f64,
    pub load_n: i32,
    pub steps: i32,
    pub peak_g: f64,
}

impl MinuteDelta {
    pub fn new(device_id: String, minute: DateTime<Utc>) -> Self {
        Self {
            device_id,
            minute,
            load_sum: 0.0,
            load_n: 0,
            steps: 0,
            peak_g: 0.0,
        }
    }

    pub fn merge(&mut self, other: &MinuteDelta) {
        assert_eq!(self.device_id, other.device_id);
        assert_eq!(self.minute, other.minute);

        self.load_sum += other.load_sum;
        self.load_n += other.load_n;
        self.steps += other.steps;

        self.peak_g = self.peak_g.max(other.peak_g);
    }
}
