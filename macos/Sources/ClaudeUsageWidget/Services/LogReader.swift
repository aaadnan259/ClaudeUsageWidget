import Foundation
import UsageCore

/// Reads Claude Code's logs off the main actor, one scan at a time.
actor LogReader {
    private let scanner = ActivityScanner()

    func read(root: URL) -> ActivityScanner.Stats {
        scanner.scan(root: root)
        return scanner.compute()
    }

    /// Made-up activity for `--demo` and snapshots: working hours over the past two weeks.
    nonisolated static func demoStats(now: Double) -> ActivityScanner.Stats {
        let scanner = ActivityScanner()
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date(timeIntervalSince1970: now))
        let hours: [[Int]] = [[9, 10, 11, 14, 15], [13, 14, 15, 20, 21], [], [11, 12, 13], [9, 10, 11, 14, 15, 16, 20, 21], [8, 9, 10, 11, 22, 23], [15, 16, 17, 18]]
        for back in 0..<14 {
            guard let day = calendar.date(byAdding: .day, value: -back, to: today) else { continue }
            for hour in hours[back % hours.count] {
                let t = day.timeIntervalSince1970 + Double(hour) * 3600 + 60
                guard t < now - 900 else { continue }
                let step: Int = (back * 7 + hour * 13) % 11 + 2
                let size: Double = Double(step) * 22_000
                for i in 0..<8 {
                    scanner.events[.init(message: "demo\(back)-\(hour)-\(i)", request: "")] =
                        .init(t: t + Double(i) * 300, tokens: size / 8, session: "demo")
                }
            }
        }
        for i in 0..<6 {
            scanner.events[.init(message: "now\(i)", request: "")] = .init(t: now - Double(i) * 60, tokens: 31_000, session: "demo")
        }
        return scanner.compute(at: now)
    }
}
