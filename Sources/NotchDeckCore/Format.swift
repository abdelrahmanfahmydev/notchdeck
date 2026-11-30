import Foundation

/// Human strings for every number the deck shows. Kept pure so the tests can
/// pin exact output.
public enum Format {
    private static let units = ["B", "KB", "MB", "GB", "TB", "PB"]

    public static func bytes(_ value: UInt64) -> String {
        bytes(Double(value))
    }

    public static func bytes(_ value: Double) -> String {
        guard value > 0 else { return "0 B" }
        var scaled = value
        var unit = 0
        while scaled >= 1000, unit < units.count - 1 {
            scaled /= 1000
            unit += 1
        }
        let decimals = unit == 0 ? 0 : (scaled >= 100 ? 0 : 1)
        return String(format: "%.\(decimals)f", scaled) + " " + units[unit]
    }

    public static func rate(_ bytesPerSecond: Double) -> String {
        bytes(max(0, bytesPerSecond)) + "/s"
    }

    public static func percent(_ value: Double) -> String {
        String(format: "%.0f%%", min(100, max(0, value)))
    }

    public static func percentFraction(_ value: Double) -> String {
        percent(value * 100)
    }

    public static func uptime(_ seconds: Double) -> String {
        let total = Int(max(0, seconds))
        let days = total / 86_400
        let hours = (total % 86_400) / 3_600
        let minutes = (total % 3_600) / 60
        if days > 0 { return "\(days)d \(hours)h" }
        if hours > 0 { return "\(hours)h \(minutes)m" }
        return "\(minutes)m"
    }

    public static func load(_ value: Double) -> String {
        String(format: "%.2f", max(0, value))
    }

    public static func clock(_ seconds: Double) -> String {
        let total = Int(max(0, seconds))
        return String(format: "%d:%02d", total / 60, total % 60)
    }
}
