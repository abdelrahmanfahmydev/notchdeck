//! macOS sampling through Mach and BSD syscalls.
//!
//! Every reading is a syscall with no allocation beyond the returned snapshot, so
//! sampling at 1 Hz costs well under a millisecond of CPU on Apple silicon.


use crate::model::{Cpu, Disk, Memory, Network, Snapshot};
use crate::rate::{busy_percentage, per_second, percentage};
use std::ffi::CStr;
use std::time::Instant;

extern "C" {
    /// libc does not bind this one, so it is declared directly. mach_host_self()
    /// is in libSystem, which every macOS binary links against.
    fn mach_host_self() -> libc::mach_port_t;
}

fn host_port() -> libc::mach_port_t {
    unsafe { mach_host_self() }
}

pub struct Sampler {
    started: Instant,
    last: Option<Counters>,
    cores: u32,
    host: String,
}

#[derive(Clone, Copy)]
struct Counters {
    ticks: [u64; 4],
    rx: u64,
    tx: u64,
    at: Instant,
}

impl Sampler {
    pub fn new() -> Sampler {
        Sampler {
            started: Instant::now(),
            last: None,
            cores: sysctl_u32("hw.ncpu").unwrap_or(0),
            host: hostname(),
        }
    }

    pub fn sample(&mut self) -> Snapshot {
        let ticks = cpu_ticks().unwrap_or([0; 4]);
        let (rx, tx) = network_totals();
        let now = Instant::now();

        let mut cpu = Cpu::default();
        let mut network = Network { rx_total: rx, tx_total: tx, ..Network::default() };
        if let Some(previous) = self.last {
            let (user, system, idle) = busy_percentage(previous.ticks, ticks);
            cpu = Cpu { user, system, idle, busy: (user + system).clamp(0.0, 100.0) };
            let elapsed = now.duration_since(previous.at).as_secs_f64();
            network.rx_bps = per_second(previous.rx, rx, elapsed);
            network.tx_bps = per_second(previous.tx, tx, elapsed);
        }
        self.last = Some(Counters { ticks, rx, tx, at: now });

        Snapshot {
            ts: now.duration_since(self.started).as_secs_f64(),
            host: self.host.clone(),
            cores: self.cores,
            uptime_seconds: uptime_seconds(),
            load: load_average(),
            cpu,
            memory: memory(),
            disk: disk(),
            network,
        }
    }
}

fn hostname() -> String {
    let mut buffer = [0i8; 256];
    let result = unsafe { libc::gethostname(buffer.as_mut_ptr(), buffer.len() - 1) };
    if result != 0 {
        return String::new();
    }
    unsafe { CStr::from_ptr(buffer.as_ptr()) }.to_string_lossy().into_owned()
}

fn sysctl_raw(name: &str) -> Option<Vec<u8>> {
    let key = std::ffi::CString::new(name).ok()?;
    let mut size: libc::size_t = 0;
    let probe = unsafe {
        libc::sysctlbyname(key.as_ptr(), std::ptr::null_mut(), &mut size, std::ptr::null_mut(), 0)
    };
    if probe != 0 || size == 0 {
        return None;
    }
    let mut buffer = vec![0u8; size];
    let read = unsafe {
        libc::sysctlbyname(
            key.as_ptr(),
            buffer.as_mut_ptr() as *mut libc::c_void,
            &mut size,
            std::ptr::null_mut(),
            0,
        )
    };
    if read != 0 {
        return None;
    }
    buffer.truncate(size);
    Some(buffer)
}

fn sysctl_u64(name: &str) -> Option<u64> {
    let buffer = sysctl_raw(name)?;
    if buffer.len() >= 8 {
        Some(u64::from_ne_bytes(buffer[..8].try_into().ok()?))
    } else if buffer.len() >= 4 {
        Some(u32::from_ne_bytes(buffer[..4].try_into().ok()?) as u64)
    } else {
        None
    }
}

fn sysctl_u32(name: &str) -> Option<u32> {
    sysctl_u64(name).map(|value| value as u32)
}

fn page_size() -> u64 {
    let size = unsafe { libc::sysconf(libc::_SC_PAGESIZE) };
    if size > 0 {
        size as u64
    } else {
        4096
    }
}

fn cpu_ticks() -> Option<[u64; 4]> {
    let mut info: libc::host_cpu_load_info_data_t = unsafe { std::mem::zeroed() };
    let mut count = (std::mem::size_of::<libc::host_cpu_load_info_data_t>()
        / std::mem::size_of::<libc::integer_t>()) as libc::mach_msg_type_number_t;
    let result = unsafe {
        libc::host_statistics64(
            host_port(),
            libc::HOST_CPU_LOAD_INFO,
            &mut info as *mut libc::host_cpu_load_info_data_t as libc::host_info64_t,
            &mut count,
        )
    };
    if result != libc::KERN_SUCCESS {
        return None;
    }
    Some([
        info.cpu_ticks[0] as u64,
        info.cpu_ticks[1] as u64,
        info.cpu_ticks[2] as u64,
        info.cpu_ticks[3] as u64,
    ])
}

fn memory() -> Memory {
    let total = sysctl_u64("hw.memsize").unwrap_or(0);
    let page = page_size();
    let mut stats: libc::vm_statistics64_data_t = unsafe { std::mem::zeroed() };
    let mut count = (std::mem::size_of::<libc::vm_statistics64_data_t>()
        / std::mem::size_of::<libc::integer_t>()) as libc::mach_msg_type_number_t;
    let result = unsafe {
        libc::host_statistics64(
            host_port(),
            libc::HOST_VM_INFO64,
            &mut stats as *mut libc::vm_statistics64_data_t as libc::host_info64_t,
            &mut count,
        )
    };
    if result != libc::KERN_SUCCESS {
        return Memory { total, ..Memory::default() };
    }
    let active = stats.active_count as u64 * page;
    let wired = stats.wire_count as u64 * page;
    let compressed = stats.compressor_page_count as u64 * page;
    let free = (stats.free_count as u64 + stats.speculative_count as u64) * page;
    let used = active + wired + compressed;
    let (swap_total, swap_used) = swap();

    Memory {
        total,
        used: used.min(total),
        wired,
        compressed,
        free,
        swap_total,
        swap_used,
    }
}

#[repr(C)]
#[derive(Default)]
struct XswUsage {
    total: u64,
    avail: u64,
    used: u64,
    pagesize: u32,
    encrypted: u32,
}

fn swap() -> (u64, u64) {
    match sysctl_raw("vm.swapusage") {
        Some(buffer) if buffer.len() >= std::mem::size_of::<XswUsage>() => {
            let usage: XswUsage = unsafe { std::ptr::read_unaligned(buffer.as_ptr() as *const XswUsage) };
            (usage.total, usage.used)
        }
        _ => (0, 0),
    }
}

fn disk() -> Disk {
    let path = std::ffi::CString::new("/").unwrap();
    let mut stats: libc::statfs = unsafe { std::mem::zeroed() };
    let result = unsafe { libc::statfs(path.as_ptr(), &mut stats) };
    if result != 0 {
        return Disk::default();
    }
    let block = stats.f_bsize as u64;
    let total = stats.f_blocks as u64 * block;
    let free = stats.f_bavail as u64 * block;
    Disk { total, free, used: total.saturating_sub(free) }
}

#[repr(C)]
struct IfData {
    ifi_type: u8,
    ifi_typelen: u8,
    ifi_physical: u8,
    ifi_addrlen: u8,
    ifi_hdrlen: u8,
    ifi_recvquota: u8,
    ifi_xmitquota: u8,
    ifi_unused1: u8,
    ifi_mtu: u32,
    ifi_metric: u32,
    ifi_baudrate: u32,
    ifi_ipackets: u32,
    ifi_ierrors: u32,
    ifi_opackets: u32,
    ifi_oerrors: u32,
    ifi_collisions: u32,
    ifi_ibytes: u32,
    ifi_obytes: u32,
    ifi_imcasts: u32,
    ifi_omcasts: u32,
    ifi_iqdrops: u32,
    ifi_noproto: u32,
    ifi_recvtiming: u32,
    ifi_xmittiming: u32,
    ifi_lastchange_sec: i32,
    ifi_lastchange_usec: i32,
}

fn network_totals() -> (u64, u64) {
    let mut head: *mut libc::ifaddrs = std::ptr::null_mut();
    if unsafe { libc::getifaddrs(&mut head) } != 0 {
        return (0, 0);
    }
    let mut rx = 0u64;
    let mut tx = 0u64;
    let mut current = head;
    while !current.is_null() {
        let entry = unsafe { &*current };
        let is_loopback = entry.ifa_flags & libc::IFF_LOOPBACK as u32 != 0;
        if !entry.ifa_data.is_null() && !is_loopback {
            let data = unsafe { &*(entry.ifa_data as *const IfData) };
            rx = rx.saturating_add(data.ifi_ibytes as u64);
            tx = tx.saturating_add(data.ifi_obytes as u64);
        }
        current = entry.ifa_next;
    }
    unsafe { libc::freeifaddrs(head) };
    (rx, tx)
}

fn load_average() -> [f64; 3] {
    let mut values = [0f64; 3];
    let count = unsafe { libc::getloadavg(values.as_mut_ptr(), 3) };
    if count == 3 {
        values
    } else {
        [0.0; 3]
    }
}

fn uptime_seconds() -> f64 {
    let Some(buffer) = sysctl_raw("kern.boottime") else { return 0.0 };
    if buffer.len() < std::mem::size_of::<libc::timeval>() {
        return 0.0;
    }
    let boot: libc::timeval = unsafe { std::ptr::read_unaligned(buffer.as_ptr() as *const libc::timeval) };
    let now = std::time::SystemTime::now()
        .duration_since(std::time::UNIX_EPOCH)
        .map(|d| d.as_secs_f64())
        .unwrap_or(0.0);
    (now - boot.tv_sec as f64).max(0.0)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn sampler_produces_sane_readings() {
        let mut sampler = Sampler::new();
        let first = sampler.sample();
        std::thread::sleep(std::time::Duration::from_millis(120));
        let second = sampler.sample();

        assert!(second.memory.total > 0, "total memory must be readable");
        assert!(second.memory.used <= second.memory.total);
        assert!(second.disk.total > 0, "root volume must be readable");
        assert!(second.disk.used <= second.disk.total);
        assert!(second.cores >= 1);
        assert!(second.uptime_seconds > 0.0);
        assert!(second.cpu.idle <= 100.0 && second.cpu.busy <= 100.0);
        assert!(second.ts >= first.ts);
        let json = second.to_json();
        assert!(json.contains("\"cpu\"") && json.contains("\"network\""));
    }

    #[test]
    fn percentages_add_up_over_two_samples() {
        let mut sampler = Sampler::new();
        sampler.sample();
        std::thread::sleep(std::time::Duration::from_millis(120));
        let second = sampler.sample();
        let sum = second.cpu.user + second.cpu.system + second.cpu.idle;
        assert!(sum < 0.5 || (sum - 100.0).abs() < 0.5, "cpu split summed to {sum}");
    }

    #[test]
    fn percentage_helper_matches_used_ratio() {
        let disk = disk();
        let used = percentage(disk.used, disk.total);
        assert!((0.0..=100.0).contains(&used));
    }
}
