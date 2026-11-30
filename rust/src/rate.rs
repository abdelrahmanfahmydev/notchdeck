//! Pure arithmetic shared by every sampler. Kept platform-free so it is testable
//! on any host and reviewable without reading unsafe code.

/// Bytes (or ticks) per second between two counter readings.
pub fn per_second(previous: u64, current: u64, elapsed_seconds: f64) -> f64 {
    if elapsed_seconds <= 0.0 || current < previous {
        return 0.0;
    }
    (current - previous) as f64 / elapsed_seconds
}

/// Percentage of a whole, clamped to 0...100 and safe when the whole is zero.
pub fn percentage(part: u64, whole: u64) -> f64 {
    if whole == 0 {
        return 0.0;
    }
    ((part as f64 / whole as f64) * 100.0).clamp(0.0, 100.0)
}

/// Busy percentage from CPU tick deltas (user, system, idle, nice).
pub fn busy_percentage(previous: [u64; 4], current: [u64; 4]) -> (f64, f64, f64) {
    let mut delta = [0u64; 4];
    for i in 0..4 {
        delta[i] = current[i].saturating_sub(previous[i]);
    }
    let total: u64 = delta.iter().sum();
    if total == 0 {
        return (0.0, 0.0, 0.0);
    }
    let user = percentage(delta[0] + delta[3], total);
    let system = percentage(delta[1], total);
    let idle = percentage(delta[2], total);
    (user, system, idle)
}

/// Human-friendly rounding: two decimals, never NaN.
pub fn round2(value: f64) -> f64 {
    if value.is_finite() {
        (value * 100.0).round() / 100.0
    } else {
        0.0
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn per_second_handles_first_sample() {
        assert_eq!(per_second(0, 0, 1.0), 0.0);
        assert_eq!(per_second(100, 300, 2.0), 100.0);
    }

    #[test]
    fn per_second_handles_counter_reset_and_zero_time() {
        assert_eq!(per_second(500, 100, 1.0), 0.0);
        assert_eq!(per_second(0, 100, 0.0), 0.0);
    }

    #[test]
    fn percentage_is_bounded() {
        assert_eq!(percentage(50, 200), 25.0);
        assert_eq!(percentage(0, 0), 0.0);
        assert_eq!(percentage(5, 1), 100.0);
    }

    #[test]
    fn busy_percentage_splits_user_and_system() {
        let (user, system, idle) = busy_percentage([10, 10, 80, 0], [30, 20, 150, 0]);
        assert!((user - 20.0).abs() < 0.001);
        assert!((system - 10.0).abs() < 0.001);
        assert!((idle - 70.0).abs() < 0.001);
    }

    #[test]
    fn busy_percentage_without_ticks_is_zero() {
        assert_eq!(busy_percentage([1, 1, 1, 1], [1, 1, 1, 1]), (0.0, 0.0, 0.0));
    }

    #[test]
    fn round2_never_returns_nan() {
        assert_eq!(round2(f64::NAN), 0.0);
        assert_eq!(round2(1.239), 1.24);
    }
}
