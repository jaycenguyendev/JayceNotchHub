import Darwin
import Foundation

struct AgentProcess {
    let pid: pid_t
    let agent: String
    /// Total CPU time used so far, in nanoseconds.
    let cpuTime: UInt64
}

/// Finds AI coding CLIs by process name, or by script name for ones that run
/// under an interpreter (node, python, bun).
struct ProcessScanner {
    static let cliAgents: [(name: String, keys: Set<String>)] = [
        ("Claude Code", ["claude"]),
        ("Codex", ["codex"]),
        ("Gemini CLI", ["gemini"]),
        ("Aider", ["aider"]),
        ("OpenCode", ["opencode"]),
        ("Cursor Agent", ["cursor-agent"]),
        ("Copilot CLI", ["copilot"]),
    ]
    private static let interpreters: Set<String> = ["node", "python", "python3", "bun", "deno", "Python"]

    private let timebase: mach_timebase_info_data_t = {
        var info = mach_timebase_info_data_t()
        mach_timebase_info(&info)
        return info
    }()

    func scan() -> [AgentProcess] {
        var pids = [pid_t](repeating: 0, count: 4096)
        let count = Int(proc_listallpids(&pids, Int32(pids.count * MemoryLayout<pid_t>.size)))
        guard count > 0 else { return [] }

        var found: [AgentProcess] = []
        for pid in pids.prefix(count) where pid > 0 {
            guard let name = processName(pid) else { continue }
            var agent = Self.agentName(forKey: name)
            if agent == nil, Self.interpreters.contains(name) {
                agent = arguments(pid).lazy.compactMap(Self.agentName(forKey:)).first
            }
            guard let agent, let cpu = cpuTime(pid) else { continue }
            found.append(AgentProcess(pid: pid, agent: agent, cpuTime: cpu))
        }
        return found
    }

    private static func agentName(forKey raw: String) -> String? {
        let key = (raw as NSString).lastPathComponent.lowercased()
        return cliAgents.first { $0.keys.contains(key) }?.name
    }

    private func processName(_ pid: pid_t) -> String? {
        var buffer = [CChar](repeating: 0, count: 256)
        guard proc_name(pid, &buffer, UInt32(buffer.count)) > 0 else { return nil }
        return String(cString: buffer)
    }

    private func cpuTime(_ pid: pid_t) -> UInt64? {
        var info = proc_taskinfo()
        let size = Int32(MemoryLayout<proc_taskinfo>.size)
        guard proc_pidinfo(pid, PROC_PIDTASKINFO, 0, &info, size) == size else { return nil }
        let ticks = info.pti_total_user + info.pti_total_system
        return ticks * UInt64(timebase.numer) / UInt64(timebase.denom)
    }

    /// The first few argv entries after the interpreter, e.g. node's script path.
    private func arguments(_ pid: pid_t) -> [String] {
        var mib: [Int32] = [CTL_KERN, KERN_PROCARGS2, pid]
        var size = 0
        guard sysctl(&mib, 3, nil, &size, nil, 0) == 0, size > 0 else { return [] }
        var buffer = [UInt8](repeating: 0, count: size)
        guard sysctl(&mib, 3, &buffer, &size, nil, 0) == 0, size > MemoryLayout<Int32>.size else { return [] }

        let argc = buffer.withUnsafeBytes { $0.load(as: Int32.self) }
        var index = MemoryLayout<Int32>.size
        while index < size, buffer[index] != 0 { index += 1 }   // executable path
        while index < size, buffer[index] == 0 { index += 1 }   // padding

        var args: [String] = []
        while index < size, args.count < min(Int(argc), 4) {
            let start = index
            while index < size, buffer[index] != 0 { index += 1 }
            args.append(String(decoding: buffer[start..<index], as: UTF8.self))
            index += 1
        }
        return Array(args.dropFirst())
    }
}
