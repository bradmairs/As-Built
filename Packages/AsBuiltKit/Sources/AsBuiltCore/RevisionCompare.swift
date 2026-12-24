import Foundation

/// 0.13: two revisions of a sheet laid over each other. What both have is grey, what only the older has is red, and what
/// only the newer has is blue.
public struct RevisionCompare: Sendable {
    public let width: Int, height: Int
    /// Red, green, blue and alpha for each pixel, top row first.
    public let pixels: [UInt8]
    /// Where the changes are, as fractions of the sheet from its top left, biggest first.
    public let areas: [Area]

    public struct Area: Hashable, Sendable { public let x: Double, y: Double, width: Double, height: Double }

    /// Each picture is a byte of grey for each pixel, 255 white, both the same size. A line that moved less than
    /// `slack` pixels counts as the same: two prints of one drawing never land on exactly the same pixels.
    public init?(old: [UInt8], new: [UInt8], width: Int, height: Int, slack: Int = 2) {
        guard width > 0, height > 0, old.count == width * height, new.count == old.count else { return nil }
        self.width = width; self.height = height
        let nearOld = Self.darkest(old, width, height, slack), nearNew = Self.darkest(new, width, height, slack)
        var out = [UInt8](repeating: 255, count: old.count * 4)
        let cell = max(8, max(width, height) / 60), columns = (width + cell - 1) / cell, rows = (height + cell - 1) / cell
        var changed = [Int](repeating: 0, count: columns * rows)
        // Ink at least this dark, with nothing half as dark near it on the other sheet, is a change.
        let ink = 110
        for i in 0..<old.count {
            let o = 255 - Int(old[i]), n = 255 - Int(new[i])
            let gone = o >= ink && (255 - Int(nearNew[i])) * 2 < o, come = n >= ink && (255 - Int(nearOld[i])) * 2 < n
            if gone {
                out[i * 4] = 220; out[i * 4 + 1] = 38; out[i * 4 + 2] = 38
            } else if come {
                out[i * 4] = 29; out[i * 4 + 1] = 100; out[i * 4 + 2] = 235
            } else {
                let grey = UInt8(255 - max(o, n) * 45 / 100)
                out[i * 4] = grey; out[i * 4 + 1] = grey; out[i * 4 + 2] = grey
            }
            if gone || come { changed[(i / width / cell) * columns + (i % width) / cell] += 1 }
        }
        pixels = out

        // Neighbouring squares with changes in them are one area. A speck isn't one.
        var seen = [Bool](repeating: false, count: changed.count), found: [(Area, Int)] = []
        for start in changed.indices where changed[start] > 0 && !seen[start] {
            var queue = [start], total = 0, left = columns, right = 0, top = rows, bottom = 0
            seen[start] = true
            while let c = queue.popLast() {
                let x = c % columns, y = c / columns
                total += changed[c]; left = min(left, x); right = max(right, x); top = min(top, y); bottom = max(bottom, y)
                for ny in max(0, y - 1)...min(rows - 1, y + 1) {
                    for nx in max(0, x - 1)...min(columns - 1, x + 1) where changed[ny * columns + nx] > 0 && !seen[ny * columns + nx] {
                        seen[ny * columns + nx] = true
                        queue.append(ny * columns + nx)
                    }
                }
            }
            guard total >= 6 else { continue }
            let x = Double(left * cell) / Double(width), y = Double(top * cell) / Double(height)
            found.append((Area(x: x, y: y, width: min(1, Double((right + 1) * cell) / Double(width)) - x, height: min(1, Double((bottom + 1) * cell) / Double(height)) - y), total))
        }
        areas = found.sorted { $0.1 > $1.1 }.map(\.0)
    }

    /// The darkest pixel within `r` of each, across and then down.
    static func darkest(_ p: [UInt8], _ w: Int, _ h: Int, _ r: Int) -> [UInt8] {
        guard r > 0 else { return p }
        var across = p, out = p
        for y in 0..<h {
            for x in 0..<w {
                var m = p[y * w + x]
                for k in max(0, x - r)...min(w - 1, x + r) { m = min(m, p[y * w + k]) }
                across[y * w + x] = m
            }
        }
        for y in 0..<h {
            let from = max(0, y - r), to = min(h - 1, y + r)
            for x in 0..<w {
                var m = across[y * w + x]
                for k in from...to { m = min(m, across[k * w + x]) }
                out[y * w + x] = m
            }
        }
        return out
    }
}
