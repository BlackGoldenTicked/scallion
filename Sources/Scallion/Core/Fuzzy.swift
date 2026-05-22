import Foundation

/// Tiny subsequence-based fuzzy scorer. Higher = better.
/// Returns nil if pattern doesn't match.
enum Fuzzy {
    static func score(_ haystack: String, pattern: String) -> Int? {
        if pattern.isEmpty { return 0 }
        let H = haystack.lowercased()
        let P = pattern.lowercased()

        // Quick prefix / contains boosts
        if H == P { return 10_000 }
        if H.hasPrefix(P) { return 5_000 - H.count }
        if H.contains(P) { return 2_000 - H.count }

        // Subsequence match with consecutive-char bonus
        var hi = H.startIndex
        var pi = P.startIndex
        var score = 0
        var lastMatched = false
        while hi < H.endIndex && pi < P.endIndex {
            if H[hi] == P[pi] {
                score += lastMatched ? 15 : 5
                pi = P.index(after: pi)
                lastMatched = true
            } else {
                lastMatched = false
                score -= 1
            }
            hi = H.index(after: hi)
        }
        return pi == P.endIndex ? score : nil
    }

    /// Score across multiple fields, returning the best.
    static func best(_ fields: [String], pattern: String) -> Int? {
        guard !pattern.isEmpty else { return 0 }
        var best: Int? = nil
        for f in fields {
            if let s = score(f, pattern: pattern) {
                if let b = best { best = max(b, s) } else { best = s }
            }
        }
        return best
    }
}
