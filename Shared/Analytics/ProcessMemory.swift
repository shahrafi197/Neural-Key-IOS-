import Foundation
import os

/// How much memory this process uses, in MB, counted as iOS counts it for its limit.
enum ProcessMemory {
    static var used: Int { info.map { megabytes($0.phys_footprint) } ?? 0 }

    /// The most it has used since it started.
    static var peak: Int { info.map { megabytes(UInt64(max(0, $0.ledger_phys_footprint_peak))) } ?? 0 }

    /// What is left before iOS closes the process; 0 when iOS doesn't say (the simulator).
    static var left: Int { megabytes(UInt64(os_proc_available_memory())) }

    private static func megabytes(_ bytes: UInt64) -> Int {
        Int(bytes / 1_048_576)
    }

    private static var info: task_vm_info_data_t? {
        var info = task_vm_info_data_t()
        var count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<natural_t>.size)
        let result = withUnsafeMutablePointer(to: &info) { pointer in
            pointer.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count)
            }
        }
        return result == KERN_SUCCESS ? info : nil
    }
}
