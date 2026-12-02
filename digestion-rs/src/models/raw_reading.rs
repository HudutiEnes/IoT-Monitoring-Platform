use chrono::{DateTime, Utc};

#[derive(Debug, Clone)]
pub struct RawReading {
    pub time: DateTime<Utc>,
    pub reading_id: i64,
    pub device_id: String,
    pub sensor_type: String,
    pub position: Option<String>,
    pub payload: serde_json::Value,
}
