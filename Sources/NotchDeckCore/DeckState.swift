import Foundation

/// Everything the app remembers between launches.
public struct DeckState: Codable, Equatable {
    public enum Tab: String, Codable, CaseIterable {
        case nowPlaying
        case system

        public var title: String {
            switch self {
            case .nowPlaying: return "Now Playing"
            case .system: return "System"
            }
        }
    }

    public var version: Int
    public var selectedTab: Tab
    public var isExpanded: Bool
    public var sampleInterval: Double
    public var collapseDelay: Double
    public var showMenuBarFallback: Bool
    public var lastSavedAt: Date?

    public init(
        version: Int = 1,
        selectedTab: Tab = .system,
        isExpanded: Bool = false,
        sampleInterval: Double = 1.0,
        collapseDelay: Double = 0.35,
        showMenuBarFallback: Bool = true,
        lastSavedAt: Date? = nil
    ) {
        self.version = version
        self.selectedTab = selectedTab
        self.isExpanded = isExpanded
        self.sampleInterval = sampleInterval
        self.collapseDelay = collapseDelay
        self.showMenuBarFallback = showMenuBarFallback
        self.lastSavedAt = lastSavedAt
    }

    private enum CodingKeys: String, CodingKey {
        case version, selectedTab, isExpanded, sampleInterval, collapseDelay, showMenuBarFallback, lastSavedAt
    }

    /// Tolerant decoding: a state file written by an older build still opens.
    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let fallback = DeckState()
        version = (try? container.decode(Int.self, forKey: .version)) ?? fallback.version
        selectedTab = (try? container.decode(Tab.self, forKey: .selectedTab)) ?? fallback.selectedTab
        isExpanded = (try? container.decode(Bool.self, forKey: .isExpanded)) ?? fallback.isExpanded
        sampleInterval = (try? container.decode(Double.self, forKey: .sampleInterval)) ?? fallback.sampleInterval
        collapseDelay = (try? container.decode(Double.self, forKey: .collapseDelay)) ?? fallback.collapseDelay
        showMenuBarFallback = (try? container.decode(Bool.self, forKey: .showMenuBarFallback)) ?? fallback.showMenuBarFallback
        lastSavedAt = try? container.decode(Date.self, forKey: .lastSavedAt)
        if sampleInterval < 0.25 { sampleInterval = fallback.sampleInterval }
    }
}
