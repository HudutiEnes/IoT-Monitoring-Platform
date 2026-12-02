use chrono::{DateTime, Utc};

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum EventType {
    Jump,
    Attempt,
    Make,
}

#[derive(Debug, Clone)]
pub struct Event {
    pub event_type: EventType,
    pub timestamp: DateTime<Utc>,
    pub device_id: String,
    pub metadata: serde_json::Map<String, serde_json::Value>,
}

impl EventType {
    pub fn as_db_str(&self) -> &'static str {
        match self {
            EventType::Jump => "jump",
            EventType::Attempt => "attempt",
            EventType::Make => "make",
        }
    }
}
