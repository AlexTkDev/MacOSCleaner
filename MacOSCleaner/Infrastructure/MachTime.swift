import Darwin

/// `proc_pid_rusage` and `PROC_PIDTASKINFO` report CPU time in mach ticks, not nanoseconds.
/// One tick is 125/3 ns on Apple silicon.
enum MachTime {
    private static let timebase: mach_timebase_info_data_t = {
        var info = mach_timebase_info_data_t()
        mach_timebase_info(&info)
        return info
    }()

    static func nanoseconds(fromTicks ticks: UInt64) -> Double {
        guard timebase.denom != 0 else { return Double(ticks) }
        return Double(ticks) * Double(timebase.numer) / Double(timebase.denom)
    }
}
