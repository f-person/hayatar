import Foundation
import SharedDefaults
import os

/// Keeps the health record of the keyboard's processes on this device. The record lives in the extension's own
/// settings, and is copied where the app can read it whenever the keyboard has full access.
final class KeyboardHealthLog {
    static let shared = KeyboardHealthLog()

    private var health: KeyboardHealth
    private var hasOpened = false
    private var hasFullAccess = false
    private let ownDefaults = UserDefaults.standard

    private init() {
        health = KeyboardHealth.stored(in: ownDefaults) ?? KeyboardHealth(since: Date())
        health.processStarted(at: Date())
        health.store(in: ownDefaults)
    }

    func keyboardOpened(hasFullAccess: Bool) {
        self.hasFullAccess = hasFullAccess
        health.opened(startSeconds: hasOpened ? nil : Self.processStart.map { Date().timeIntervalSince($0) })
        hasOpened = true
        measureAndStore()
    }

    func keyboardClosed() {
        health.closed()
        measureAndStore()
    }

    func memoryWarned() {
        health.memoryWarned()
        measureAndStore()
    }

    private func measureAndStore() {
        if let footprint = Self.footprintMegabytes {
            health.measured(footprintMegabytes: footprint, availableMegabytes: Self.availableMegabytes)
        }
        health.store(in: ownDefaults)
        if hasFullAccess, let shared = UserDefaults(suiteName: SharedDefaults.appGroupID) {
            health.store(in: shared)
        }
    }

    private static let bytesPerMegabyte = 1_048_576.0

    private static var footprintMegabytes: Double? {
        var info = task_vm_info_data_t()
        var count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<integer_t>.size)
        let result = withUnsafeMutablePointer(to: &info) { pointer in
            pointer.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count)
            }
        }
        return result == KERN_SUCCESS ? Double(info.phys_footprint) / bytesPerMegabyte : nil
    }

    /// The simulator sets no limit and answers 0.
    private static var availableMegabytes: Double? {
        let available = os_proc_available_memory()
        return available > 0 ? Double(available) / bytesPerMegabyte : nil
    }

    private static let processStart: Date? = {
        var info = kinfo_proc()
        var size = MemoryLayout<kinfo_proc>.stride
        var name: [Int32] = [CTL_KERN, KERN_PROC, KERN_PROC_PID, getpid()]
        guard sysctl(&name, UInt32(name.count), &info, &size, nil, 0) == 0 else { return nil }
        let start = info.kp_proc.p_un.__p_starttime
        return Date(timeIntervalSince1970: Double(start.tv_sec) + Double(start.tv_usec) / 1e6)
    }()
}
