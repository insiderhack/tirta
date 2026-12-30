import Darwin

struct MemorySampler {
    private let host = mach_host_self()
    private var swapping = RateCounter()

    mutating func sample() -> MemoryUsage {
        var usage = MemoryUsage()
        var stats = vm_statistics64()
        var count = mach_msg_type_number_t(MemoryLayout<vm_statistics64>.size / MemoryLayout<integer_t>.size)
        let result = withUnsafeMutablePointer(to: &stats) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics64(host, HOST_VM_INFO64, $0, &count)
            }
        }
        if result == KERN_SUCCESS {
            let page = UInt64(getpagesize())
            let anonymous = UInt64(stats.internal_page_count)
            let purgeable = UInt64(stats.purgeable_count)
            usage.app = (anonymous > purgeable ? anonymous - purgeable : 0) * page
            usage.wired = UInt64(stats.wire_count) * page
            usage.compressed = UInt64(stats.compressor_page_count) * page
            usage.swapping = swapping.rate(incoming: stats.swapins * page, outgoing: stats.swapouts * page)
            usage.cached = (UInt64(stats.external_page_count) + purgeable) * page
        }

        var swap = xsw_usage()
        var size = MemoryLayout<xsw_usage>.size
        if sysctlbyname("vm.swapusage", &swap, &size, nil, 0) == 0 { usage.swapUsed = swap.xsu_used }

        var level: Int32 = 0
        size = MemoryLayout<Int32>.size
        if sysctlbyname("kern.memorystatus_vm_pressure_level", &level, &size, nil, 0) == 0 {
            usage.pressure = level >= 4 ? .critical : level >= 2 ? .warning : .normal
        }
        return usage
    }
}
