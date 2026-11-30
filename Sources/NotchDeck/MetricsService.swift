import CMetrics
import Foundation
import NotchDeckCore

/// Samples the Rust core on a timer. `NOTCHDECK_DEMO=1` swaps in deterministic
/// readings so the UI test can assert exact numbers.
final class MetricsService {
    private var timer: Timer?
    private var index = 0
    private let demo = ProcessInfo.processInfo.environment["NOTCHDECK_DEMO"] == "1"

    func start(interval: TimeInterval, onSnapshot: @escaping (MetricsSnapshot) -> Void) {
        stop()
        let clamped = max(0.25, interval)
        if !demo {
            _ = nd_init()
        }
        let timer = Timer(timeInterval: clamped, repeats: true) { [weak self] _ in
            guard let self else { return }
            if let snapshot = self.sample() {
                onSnapshot(snapshot)
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
        if let first = sample() {
            onSnapshot(first)
        }
    }

    func stop() {
        timer?.invalidate()
        timer = nil
    }

    private func sample() -> MetricsSnapshot? {
        if demo {
            index += 1
            return MetricsSnapshot.demo(index: index)
        }
        guard let pointer = nd_sample_json() else { return nil }
        defer { nd_free(pointer) }
        return try? MetricsSnapshot.decode(String(cString: pointer))
    }
}
