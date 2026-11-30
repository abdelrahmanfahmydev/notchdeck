import Foundation

/// One reading from the Rust sampler. The JSON contract lives in
/// `rust/src/model.rs`; this type decodes it with `convertFromSnakeCase`.
public struct MetricsSnapshot: Codable, Equatable {
    public struct CPU: Codable, Equatable {
        public var user: Double = 0
        public var system: Double = 0
        public var idle: Double = 0
        public var busy: Double = 0
    }

    public struct Memory: Codable, Equatable {
        public var total: UInt64 = 0
        public var used: UInt64 = 0
        public var wired: UInt64 = 0
        public var compressed: UInt64 = 0
        public var free: UInt64 = 0
        public var swapTotal: UInt64 = 0
        public var swapUsed: UInt64 = 0

        public var usedFraction: Double {
            guard total > 0 else { return 0 }
            return min(1, Double(used) / Double(total))
        }
    }

    public struct Disk: Codable, Equatable {
        public var total: UInt64 = 0
        public var free: UInt64 = 0
        public var used: UInt64 = 0

        public var usedFraction: Double {
            guard total > 0 else { return 0 }
            return min(1, Double(used) / Double(total))
        }
    }

    public struct Network: Codable, Equatable {
        public var rxBps: Double = 0
        public var txBps: Double = 0
        public var rxTotal: UInt64 = 0
        public var txTotal: UInt64 = 0
    }

    public struct Load: Codable, Equatable {
        public var one: Double = 0
        public var five: Double = 0
        public var fifteen: Double = 0
    }

    public var ts: Double = 0
    public var host: String = ""
    public var cores: UInt32 = 0
    public var uptimeSeconds: Double = 0
    public var load: Load = Load()
    public var cpu: CPU = CPU()
    public var memory: Memory = Memory()
    public var disk: Disk = Disk()
    public var network: Network = Network()

    public init() {}

    public static func decoder() -> JSONDecoder {
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        return decoder
    }

    /// Decode one JSON reading from the Rust sampler.
    public static func decode(_ json: String) throws -> MetricsSnapshot {
        guard let data = json.data(using: .utf8) else {
            throw DecodingError.dataCorrupted(.init(codingPath: [], debugDescription: "not utf8"))
        }
        return try decoder().decode(MetricsSnapshot.self, from: data)
    }

    /// A deterministic reading used by the UI tests when `NOTCHDECK_DEMO=1`.
    public static func demo(index: Int) -> MetricsSnapshot {
        var snapshot = MetricsSnapshot()
        let wave = Double(index % 60)
        snapshot.ts = wave
        snapshot.host = "demo"
        snapshot.cores = 10
        snapshot.uptimeSeconds = 3600 * 26
        snapshot.load = Load(one: 1.5, five: 1.2, fifteen: 0.9)
        snapshot.cpu = CPU(user: 18 + wave, system: 7, idle: 75 - wave, busy: 25 + wave)
        snapshot.memory = Memory(
            total: 16 * 1024 * 1024 * 1024,
            used: UInt64(9.5 * 1024 * 1024 * 1024),
            wired: UInt64(2 * 1024 * 1024 * 1024),
            compressed: UInt64(512 * 1024 * 1024),
            free: UInt64(6 * 1024 * 1024 * 1024),
            swapTotal: 2 * 1024 * 1024 * 1024,
            swapUsed: UInt64(128 * 1024 * 1024)
        )
        snapshot.disk = Disk(
            total: 500 * 1000 * 1000 * 1000,
            free: 210 * 1000 * 1000 * 1000,
            used: 290 * 1000 * 1000 * 1000
        )
        snapshot.network = Network(
            rxBps: 1_250_000 + wave * 10_000,
            txBps: 240_000 + wave * 1_000,
            rxTotal: 9_000_000_000,
            txTotal: 700_000_000
        )
        return snapshot
    }
}
