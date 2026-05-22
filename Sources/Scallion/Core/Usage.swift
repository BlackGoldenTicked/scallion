import Foundation

/// Tracks how often and how recently each command/app is used,
/// then blends that into the ranking score (Raycast-style).
///
/// Score formula (no fuzzy pattern):
///     base = useCount * 50 + recencyBoost
/// where recencyBoost decays exponentially with hours since last use.
///
/// When a fuzzy pattern is present, the fuzzy score dominates and we
/// add a small frequency tiebreaker.
@MainActor
final class UsageTracker: ObservableObject {
    struct Stat: Codable {
        var count: Int
        var lastUsed: Date
    }

    @Published private var stats: [String: Stat] = [:]
    private let storeURL: URL
    private let half: TimeInterval = 7 * 24 * 3600   // 1-week half-life

    init() {
        let dir = try! ClipboardStore.appSupportDir()
        self.storeURL = dir.appendingPathComponent("usage.json")
        load()
    }

    func record(_ id: String) {
        let now = Date()
        if var existing = stats[id] {
            existing.count += 1
            existing.lastUsed = now
            stats[id] = existing
        } else {
            stats[id] = Stat(count: 1, lastUsed: now)
        }
        save()
    }

    /// Returns a frequency × recency score (0 if never used).
    func score(for id: String) -> Int {
        guard let s = stats[id] else { return 0 }
        let dt = Date().timeIntervalSince(s.lastUsed)
        let decay = exp(-dt / half)                  // 1 → fresh, 0 → ancient
        let countBoost = Double(s.count) * 50
        let recencyBoost = decay * 300
        return Int(countBoost + recencyBoost)
    }

    private func save() {
        do {
            let data = try JSONEncoder().encode(stats)
            try data.write(to: storeURL, options: .atomic)
        } catch {
            NSLog("Usage save failed: \(error)")
        }
    }

    private func load() {
        guard let data = try? Data(contentsOf: storeURL),
              let parsed = try? JSONDecoder().decode([String: Stat].self, from: data) else { return }
        self.stats = parsed
    }
}
