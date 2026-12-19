#if BENCHMARK
import AppKit
import Darwin
import ColorStillCore

/// Reproducible performance harness, compiled only into `script/benchmark.sh` builds (`-DBENCHMARK`).
/// Release builds contain none of this. It runs against a temporary, seeded library and quits when done.
@MainActor
enum Benchmark {
    static let directory = FileManager.default.temporaryDirectory
        .appendingPathComponent("ColorStillBenchmark-\(ProcessInfo.processInfo.processIdentifier)", isDirectory: true)

    /// A large library: years of picking, many favorites and palettes.
    static func makeLibrary() -> LibraryStore {
        let url = directory.appendingPathComponent("Library.json")
        try? FileManager.default.removeItem(at: directory)
        try? LibraryFile(url: url).save(seedSnapshot())
        UserDefaults.standard.set(500, forKey: PreferenceKey.historyLimit)
        return LibraryStore(url: url)
    }

    static func seedSnapshot() -> LibrarySnapshot {
        var rng = SystemRandomNumberGenerator()
        func color() -> ColorValue {
            ColorValue(red8: .random(in: 0...255, using: &rng), green8: .random(in: 0...255, using: &rng), blue8: .random(in: 0...255, using: &rng))
        }
        let now = Date()
        let history = (0..<500).map { HistoryEntry(color: color(), date: now.addingTimeInterval(Double(-$0 * 60)), source: .sampled, sourceSpaceName: "Display P3") }
        let favorites = (0..<200).map { _ in SavedColor(color: color(), addedAt: now) }
        let palettes = (0..<30).map { i in Palette(name: "Palette \(i)", colors: (0..<40).map { _ in SavedColor(color: color(), addedAt: now) }, createdAt: now) }
        return LibrarySnapshot(current: CurrentColorState(color: history[0].color, source: .sampled), history: history, favorites: favorites, palettes: palettes)
    }

    static func run(model: AppModel) {
        Task { @MainActor in
            var results: [(String, String)] = []
            func record(_ key: String, _ value: Double, _ digits: Int = 1) { results.append((key, String(format: "%.\(digits)f", value))) }

            // Launch: process start to the first main-window appearance.
            while model.windows.frontmost == nil { try? await Task.sleep(for: .milliseconds(5)) }
            record("launch_to_window_ms", (Date().timeIntervalSince1970 - processStartTime()) * 1000)
            model.navigate(to: .current)
            try? await Task.sleep(for: .seconds(1.5))

            // Continuous edit: a 10 s hue drag at 60 updates per second.
            let dragUpdates = 600
            var cpu = cpuSeconds(), clock = ContinuousClock.now
            var hsb = model.edit.hsb
            for i in 0..<dragUpdates {
                hsb.hue = Double(i % 360)
                let value = hsb
                model.updateEdit { $0.setHSB(value) }
                try? await Task.sleep(for: .milliseconds(16))
            }
            var elapsed = (ContinuousClock.now - clock).seconds
            record("drag_cpu_percent", (cpuSeconds() - cpu) / elapsed * 100)
            record("drag_cpu_ms_per_update", (cpuSeconds() - cpu) / Double(dragUpdates) * 1000, 2)
            try? await Task.sleep(for: .seconds(2))

            // Discrete changes: 40 picks/restores, each recorded in history and saved.
            cpu = cpuSeconds(); clock = .now
            let history = model.library.history
            for i in 0..<40 {
                model.apply(history[i % history.count].color, source: .sampled)
                try? await Task.sleep(for: .milliseconds(250))
            }
            elapsed = (ContinuousClock.now - clock).seconds
            record("discrete_cpu_ms_per_change", (cpuSeconds() - cpu) / 40 * 1000, 2)
            try? await Task.sleep(for: .seconds(2))

            // Idle: nothing happening for 10 s.
            cpu = cpuSeconds(); clock = .now
            try? await Task.sleep(for: .seconds(10))
            elapsed = (ContinuousClock.now - clock).seconds
            record("idle_cpu_percent", (cpuSeconds() - cpu) / elapsed * 100, 3)

            // Persistence of the large library.
            let snapshot = model.library.snapshot
            let file = LibraryFile(url: directory.appendingPathComponent("Timing.json"))
            clock = .now
            for _ in 0..<20 { try? file.save(snapshot) }
            record("save_ms", (ContinuousClock.now - clock).seconds / 20 * 1000, 2)
            clock = .now
            for _ in 0..<20 { _ = file.load() }
            record("load_ms", (ContinuousClock.now - clock).seconds / 20 * 1000, 2)
            record("library_kb", Double((try? Data(contentsOf: file.url).count) ?? 0) / 1024)

            // Correctness: after all the debounced background saves, disk must match memory exactly.
            model.library.saveNow()
            if case .loaded(let onDisk) = LibraryFile(url: model.library.fileURL).load() {
                let memory = model.library.snapshot
                let exact = onDisk == memory
                record("persisted_exact", exact ? 1 : 0, 0)
                record("persisted_matches", equivalent(onDisk, memory) ? 1 : 0, 0)
            } else {
                record("persisted_matches", 0, 0)
            }

            record("footprint_mb", Double(physFootprint()) / 1_048_576)

            print("BENCHMARK_RESULTS " + results.map { "\($0.0)=\($0.1)" }.joined(separator: " "))
            try? FileManager.default.removeItem(at: directory)
            // The bare benchmark binary has its own preferences domain (not the app's); leave nothing behind.
            if Bundle.main.bundleIdentifier == nil {
                UserDefaults.standard.removePersistentDomain(forName: ProcessInfo.processInfo.processName)
            }
            exit(0)
        }
    }

    /// Same entries, order and colors; dates equal to the second (the file stores whole-second ISO-8601 dates).
    private static func equivalent(_ a: LibrarySnapshot, _ b: LibrarySnapshot) -> Bool {
        func second(_ d: Date) -> Int { Int(d.timeIntervalSince1970.rounded(.down)) }
        let history = a.history.map { "\($0.id)\($0.color)\(second($0.date))\($0.source)" } == b.history.map { "\($0.id)\($0.color)\(second($0.date))\($0.source)" }
        let favorites = a.favorites.map { "\($0.id)\($0.color)" } == b.favorites.map { "\($0.id)\($0.color)" }
        let palettes = a.palettes.map { "\($0.id)\($0.name)\($0.colors.map(\.id))" } == b.palettes.map { "\($0.id)\($0.name)\($0.colors.map(\.id))" }
        print("BENCHMARK_DIFF history=\(history) favorites=\(favorites) palettes=\(palettes) current=\(a.current == b.current) counts=\(a.history.count)/\(b.history.count)")
        return history && favorites && palettes && a.current == b.current
    }

    private static func cpuSeconds() -> Double {
        var usage = rusage()
        getrusage(RUSAGE_SELF, &usage)
        func seconds(_ t: timeval) -> Double { Double(t.tv_sec) + Double(t.tv_usec) / 1_000_000 }
        return seconds(usage.ru_utime) + seconds(usage.ru_stime)
    }

    private static func processStartTime() -> Double {
        var info = kinfo_proc()
        var size = MemoryLayout<kinfo_proc>.stride
        var mib: [Int32] = [CTL_KERN, KERN_PROC, KERN_PROC_PID, getpid()]
        sysctl(&mib, 4, &info, &size, nil, 0)
        let start = info.kp_proc.p_un.__p_starttime
        return Double(start.tv_sec) + Double(start.tv_usec) / 1_000_000
    }

    private static func physFootprint() -> UInt64 {
        var info = task_vm_info_data_t()
        var count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<integer_t>.size)
        let result = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count) }
        }
        return result == KERN_SUCCESS ? info.phys_footprint : 0
    }
}

private extension Duration {
    var seconds: Double { Double(components.seconds) + Double(components.attoseconds) / 1e18 }
}
#endif
