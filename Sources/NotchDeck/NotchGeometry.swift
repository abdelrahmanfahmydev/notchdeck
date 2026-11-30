import AppKit

/// Where the deck hangs on a given screen.
public struct NotchLayout {
    public var anchor: CGRect
    public var notchWidth: CGFloat
    public var notchHeight: CGFloat
    public var hasPhysicalNotch: Bool
}

public enum NotchGeometry {
    /// On a notched Mac the deck sits exactly in the notch gap. Everywhere else
    /// (external display, older Mac, CI runner) it falls back to a synthetic
    /// notch centred in the menu bar.
    public static func layout(for screen: NSScreen) -> NotchLayout {
        let frame = screen.frame
        let menuBarHeight = max(0, frame.maxY - screen.visibleFrame.maxY)
        var notchWidth: CGFloat = 220
        var notchHeight: CGFloat = max(menuBarHeight, 24)
        var hasNotch = false

        if #available(macOS 12.0, *) {
            let inset = screen.safeAreaInsets.top
            if inset > 0, let left = screen.auxiliaryTopLeftArea, let right = screen.auxiliaryTopRightArea {
                hasNotch = true
                notchWidth = max(120, frame.width - left.width - right.width)
                notchHeight = inset
            }
        }

        let anchor = CGRect(
            x: frame.midX - notchWidth / 2,
            y: frame.maxY - notchHeight,
            width: notchWidth,
            height: notchHeight
        )
        return NotchLayout(
            anchor: anchor,
            notchWidth: notchWidth,
            notchHeight: notchHeight,
            hasPhysicalNotch: hasNotch
        )
    }
}
