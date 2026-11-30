//! Snapshot model and its JSON encoding. Platform-free so it is unit tested on
//! every host, and so the Swift side has one documented contract to decode.

use crate::rate::round2;

#[derive(Default, Debug, Clone)]
pub struct Cpu {
    pub user: f64,
    pub system: f64,
    pub idle: f64,
    pub busy: f64,
}

#[derive(Default, Debug, Clone)]
pub struct Memory {
    pub total: u64,
    pub used: u64,
    pub wired: u64,
    pub compressed: u64,
    pub free: u64,
    pub swap_total: u64,
    pub swap_used: u64,
}

#[derive(Default, Debug, Clone)]
pub struct Disk {
    pub total: u64,
    pub free: u64,
    pub used: u64,
}

#[derive(Default, Debug, Clone)]
pub struct Network {
    pub rx_bps: f64,
    pub tx_bps: f64,
    pub rx_total: u64,
    pub tx_total: u64,
}

#[derive(Default, Debug, Clone)]
pub struct Snapshot {
    pub ts: f64,
    pub host: String,
    pub cores: u32,
    pub uptime_seconds: f64,
    pub load: [f64; 3],
    pub cpu: Cpu,
    pub memory: Memory,
    pub disk: Disk,
    pub network: Network,
}

fn escape(value: &str) -> String {
    let mut out = String::with_capacity(value.len());
    for ch in value.chars() {
        match ch {
            '"' => out.push_str("\\\""),
            '\\' => out.push_str("\\\\"),
            '\n' => out.push_str("\\n"),
            '\r' => out.push_str("\\r"),
            '\t' => out.push_str("\\t"),
            c if (c as u32) < 0x20 => out.push_str(&format!("\\u{:04x}", c as u32)),
            c => out.push(c),
        }
    }
    out
}

impl Snapshot {
    pub fn to_json(&self) -> String {
        format!(
            concat!(
                "{{\"ts\":{ts},\"host\":\"{host}\",\"cores\":{cores},\"uptime_seconds\":{uptime},",
                "\"load\":{{\"one\":{l1},\"five\":{l5},\"fifteen\":{l15}}},",
                "\"cpu\":{{\"user\":{cu},\"system\":{cs},\"idle\":{ci},\"busy\":{cb}}},",
                "\"memory\":{{\"total\":{mt},\"used\":{mu},\"wired\":{mw},\"compressed\":{mc},",
                "\"free\":{mf},\"swap_total\":{mst},\"swap_used\":{msu}}},",
                "\"disk\":{{\"total\":{dt},\"free\":{df},\"used\":{du}}},",
                "\"network\":{{\"rx_bps\":{nrx},\"tx_bps\":{ntx},\"rx_total\":{nrxt},\"tx_total\":{ntxt}}}",
                "}}"
            ),
            ts = round2(self.ts),
            host = escape(&self.host),
            cores = self.cores,
            uptime = round2(self.uptime_seconds),
            l1 = round2(self.load[0]),
            l5 = round2(self.load[1]),
            l15 = round2(self.load[2]),
            cu = round2(self.cpu.user),
            cs = round2(self.cpu.system),
            ci = round2(self.cpu.idle),
            cb = round2(self.cpu.busy),
            mt = self.memory.total,
            mu = self.memory.used,
            mw = self.memory.wired,
            mc = self.memory.compressed,
            mf = self.memory.free,
            mst = self.memory.swap_total,
            msu = self.memory.swap_used,
            dt = self.disk.total,
            df = self.disk.free,
            du = self.disk.used,
            nrx = round2(self.network.rx_bps),
            ntx = round2(self.network.tx_bps),
            nrxt = self.network.rx_total,
            ntxt = self.network.tx_total,
        )
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn json_has_every_documented_field() {
        let snapshot = Snapshot {
            ts: 12.345,
            host: "lab".into(),
            cores: 10,
            uptime_seconds: 99.0,
            load: [1.0, 2.0, 3.0],
            cpu: Cpu { user: 10.0, system: 5.0, idle: 85.0, busy: 15.0 },
            memory: Memory { total: 100, used: 40, wired: 10, compressed: 5, free: 60, swap_total: 200, swap_used: 7 },
            disk: Disk { total: 500, free: 200, used: 300 },
            network: Network { rx_bps: 1.5, tx_bps: 2.5, rx_total: 9, tx_total: 8 },
        };
        let json = snapshot.to_json();
        for field in [
            "\"ts\":12.35", "\"host\":\"lab\"", "\"cores\":10", "\"uptime_seconds\":99",
            "\"one\":1", "\"cpu\":{", "\"busy\":15", "\"swap_used\":7",
            "\"disk\":{", "\"rx_bps\":1.5", "\"tx_total\":8",
        ] {
            assert!(json.contains(field), "missing {field} in {json}");
        }
        assert!(json.starts_with('{') && json.ends_with('}'));
    }

    #[test]
    fn json_escapes_hostile_host_names() {
        let mut snapshot = Snapshot::default();
        snapshot.host = "quote\" back\\slash".into();
        let json = snapshot.to_json();
        assert!(json.contains("quote\\\" back\\\\slash"), "{json}");
    }

    #[test]
    fn empty_snapshot_is_still_valid_json() {
        let json = Snapshot::default().to_json();
        assert_eq!(json.matches('{').count(), json.matches('}').count());
    }
}
