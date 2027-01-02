import Foundation

/// Which versions someone hasn't had the news of yet (0.17.4; SETSTRA.s rule), for What's New.
public enum Updates {
    /// "0.104.3" as numbers to compare. Nil for anything else.
    static func numbers(_ version: String) -> [Int]? {
        let parts = version.split(separator: ".", omittingEmptySubsequences: false).map { Int($0) }
        guard (1...4).contains(parts.count), !parts.contains(nil) else { return nil }
        let n = parts.compactMap { $0 }
        return n + Array(repeating: 0, count: 4 - n.count)
    }

    /// The versions in `all` after `seen`, up to `current`, newest first. When what was seen can't be read, only the current one.
    public static func since(_ seen: String, current: String, in all: [String]) -> [String] {
        guard let now = numbers(current) else { return [] }
        guard let last = numbers(seen) else { return all.filter { $0 == current } }
        return all.compactMap { v in numbers(v).map { (v, $0) } }
            .filter { last.lexicographicallyPrecedes($0.1) && !now.lexicographicallyPrecedes($0.1) }
            .sorted { $1.1.lexicographicallyPrecedes($0.1) }
            .map(\.0)
    }
}
