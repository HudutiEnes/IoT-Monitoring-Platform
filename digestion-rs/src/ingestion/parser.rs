use serde_json::Value;

use crate::models::distance::DistanceSample;
use crate::models::imu::ImuSample;
use crate::models::raw_reading::RawReading;

#[derive(Debug, Clone, Copy, PartialEq, Eq, Hash)]
pub enum SensorKind {
    Waist,
    Wrist,
    Hoop,
}

#[derive(Debug, Clone)]
pub enum ParsedSamples {
    Imu(Vec<ImuSample>),
    Distance(Vec<DistanceSample>),
}

#[derive(Debug, Clone)]
pub struct ParsedBatch {
    pub kind: SensorKind,
    pub rate_hz: f64,
    pub samples: ParsedSamples,
}

pub fn get_sample_rate(reading: &RawReading) -> Option<f64> {
    reading
        .payload
        .get("rate_hz")?
        .as_f64()
        .filter(|rate| rate.is_finite() && (1.0..=1000.0).contains(rate))
}

pub fn get_samples(reading: &RawReading) -> Option<&Vec<Value>> {
    reading
        .payload
        .get("samples")?
        .as_array()
        .filter(|sample| !sample.is_empty() && sample.len() <= 2000)
}

pub fn sensor_kind(reading: &RawReading) -> Option<SensorKind> {
    match reading.sensor_type.as_str() {
        "mpu6050" => match reading.position.as_deref() {
            Some("wrist") => Some(SensorKind::Wrist),

            Some("waist") => Some(SensorKind::Waist),

            _ => None,
        },
        "vl53l0x" => Some(SensorKind::Hoop),

        _ => None,
    }
}

pub fn parse_imu_sample(value: &Value) -> Option<ImuSample> {
    let items = value.as_array()?;
    if items.len() != 6 {
        return None;
    }

    let nums: [f64; 6] = [
        finite_f64(&items[0])?,
        finite_f64(&items[1])?,
        finite_f64(&items[2])?,
        finite_f64(&items[3])?,
        finite_f64(&items[4])?,
        finite_f64(&items[5])?,
    ];

    Some(ImuSample {
        ax: nums[0],
        ay: nums[1],
        az: nums[2],
        gx: nums[3],
        gy: nums[4],
        gz: nums[5],
    })
}

fn finite_f64(v: &Value) -> Option<f64> {
    v.as_f64().filter(|n| !n.is_infinite() && !n.is_nan())
}

pub fn parse_distance_sample(value: &Value) -> Option<DistanceSample> {
    let num = finite_f64(value);
    let filtered_num = num.filter(|n| (30.0..=2000.0).contains(n))?;

    Some(DistanceSample {
        distance_mm: filtered_num,
    })
}

pub fn parse_readings(reading: &RawReading) -> Option<ParsedBatch> {
    let kind = sensor_kind(reading)?;
    let rate_hz = get_sample_rate(reading)?;
    let samples = get_samples(reading)?;

    let parsed_samples = match kind {
        SensorKind::Waist | SensorKind::Wrist => {
            let parsed_samples = samples
                .iter()
                .map(|s| parse_imu_sample(s))
                .collect::<Option<Vec<ImuSample>>>()?;

            ParsedSamples::Imu(parsed_samples)
        }
        SensorKind::Hoop => {
            let parsed_samples = samples
                .iter()
                .map(|s| parse_distance_sample(s))
                .collect::<Option<Vec<DistanceSample>>>()?;
            ParsedSamples::Distance(parsed_samples)
        }
    };

    Some(ParsedBatch {
        kind,
        rate_hz,
        samples: parsed_samples,
    })
}

#[cfg(test)]
mod tests {
    use super::*;
    use chrono::Utc;
    use serde_json::json;

    fn make_reading(
        sensor_type: &str,
        position: Option<&str>,
        payload: serde_json::Value,
    ) -> RawReading {
        RawReading {
            time: Utc::now(),
            reading_id: 1,
            device_id: "test-device".to_string(),
            sensor_type: sensor_type.to_string(),
            position: position.map(String::from),
            payload,
        }
    }

    #[test]
    fn parses_valid_imu_sample() {
        let value = json!([1.0, 2.0, 9.8, 0.1, 0.2, 0.3]);

        let sample = parse_imu_sample(&value).unwrap();

        assert_eq!(sample.ax, 1.0);
        assert_eq!(sample.ay, 2.0);
        assert_eq!(sample.az, 9.8);
        assert_eq!(sample.gx, 0.1);
        assert_eq!(sample.gy, 0.2);
        assert_eq!(sample.gz, 0.3);
    }

    #[test]
    fn rejects_imu_sample_with_wrong_length() {
        let value = json!([1.0, 2.0, 3.0]);

        assert!(parse_imu_sample(&value).is_none());
    }

    #[test]
    fn rejects_imu_sample_with_non_numeric_value() {
        let value = json!([1.0, 2.0, "invalid", 0.1, 0.2, 0.3]);

        assert!(parse_imu_sample(&value).is_none());
    }

    #[test]
    fn parses_valid_distance_sample() {
        let value = json!(500.0);

        let sample = parse_distance_sample(&value).unwrap();

        assert_eq!(sample.distance_mm, 500.0);
    }

    #[test]
    fn rejects_distance_below_range() {
        let value = json!(20.0);

        assert!(parse_distance_sample(&value).is_none());
    }

    #[test]
    fn rejects_distance_above_range() {
        let value = json!(2500.0);

        assert!(parse_distance_sample(&value).is_none());
    }

    #[test]
    fn rejects_non_numeric_distance() {
        let value = json!("500");

        assert!(parse_distance_sample(&value).is_none());
    }

    #[test]
    fn parses_valid_waist_reading() {
        let reading = make_reading(
            "mpu6050",
            Some("waist"),
            json!({
                "rate_hz": 100.0,
                "samples": [
                    [1.0, 2.0, 9.8, 0.1, 0.2, 0.3],
                    [1.1, 2.1, 9.7, 0.2, 0.3, 0.4]
                ]
            }),
        );

        let result = parse_readings(&reading);

        assert!(result.is_some());
    }

    #[test]
    fn parses_valid_wrist_reading() {
        let reading = make_reading(
            "mpu6050",
            Some("wrist"),
            json!({
                "rate_hz": 100.0,
                "samples": [
                    [1.0, 2.0, 9.8, 0.1, 0.2, 0.3]
                ]
            }),
        );

        let result = parse_readings(&reading);

        assert!(result.is_some());
    }

    #[test]
    fn parses_valid_hoop_reading() {
        let reading = make_reading(
            "vl53l0x",
            None,
            json!({
                "rate_hz": 30.0,
                "samples": [500.0, 510.0, 520.0]
            }),
        );

        let result = parse_readings(&reading);

        assert!(result.is_some());
    }

    #[test]
    fn rejects_unknown_sensor() {
        let reading = make_reading(
            "unknown",
            None,
            json!({
                "rate_hz": 100.0,
                "samples": [500.0]
            }),
        );

        let result = parse_readings(&reading);

        assert!(result.is_none());
    }
}
