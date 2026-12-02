use digestion_rs::processing::imu;

fn average_magnitude(samples: &[[f64; 3]]) -> Option<f64> {
    if samples.len() == 0 {
        return None;
    }

    let mut sum = 0.0;

    for sample in samples.iter() {
        let magnitude = imu::acceleration_magnitude(sample[0], sample[1], sample[2]).unwrap_or(0.0);
        sum += magnitude;
    }
    return Some(sum / samples.len() as f64);
}

fn main() {
    let samples = [[0.0, 0.0, 9.81], [3.0, 4.0, 0.0], [1.0, 2.0, 9.5]];

    for val in samples {
        let loop_result = imu::acceleration_magnitude(val[0], val[1], val[2]).unwrap_or(0.0);
        println!("Samples acceleration magnitude: {}", loop_result);
    }

    match average_magnitude(&samples) {
        Some(val) => println!("Average magnitude: {val}"),
        None => println!("Can't divide by 0"),
    };
}
