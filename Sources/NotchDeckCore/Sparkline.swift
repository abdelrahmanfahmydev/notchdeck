import CoreGraphics
import Foundation

/// Turns a value history into a normalised line. Pure geometry: no view code, so
/// the shape can be asserted in tests.
public enum Sparkline {
    public static func points(values: [Double], in size: CGSize, ceiling: Double? = nil) -> [CGPoint] {
        guard size.width > 0, size.height > 0, values.count > 1 else { return [] }
        let top = max(ceiling ?? (values.max() ?? 1), 0.000_001)
        let step = size.width / CGFloat(values.count - 1)
        return values.enumerated().map { pair -> CGPoint in
            let ratio = min(1, max(0, pair.element / top))
            return CGPoint(x: CGFloat(pair.offset) * step, y: size.height * (1 - CGFloat(ratio)))
        }
    }

    public static func path(values: [Double], in size: CGSize, ceiling: Double? = nil) -> CGPath {
        let path = CGMutablePath()
        let pts = points(values: values, in: size, ceiling: ceiling)
        guard let first = pts.first else { return path }
        path.move(to: first)
        for point in pts.dropFirst() {
            path.addLine(to: point)
        }
        return path
    }
}
