import AsBuiltCore
import Foundation

enum Format {
    static func day(_ d: Date?) -> String {
        guard let d else { return "—" }
        return d.formatted(date: .abbreviated, time: .omitted)
    }

    static func dateTime(_ d: Date?) -> String {
        guard let d else { return "—" }
        return d.formatted(date: .abbreviated, time: .shortened)
    }

    static func bytes(_ n: Int?) -> String {
        guard let n else { return "—" }
        return ByteCountFormatter.string(fromByteCount: Int64(n), countStyle: .file)
    }

    static func duration(_ seconds: Double?) -> String? {
        guard let seconds, seconds > 0 else { return nil }
        let s = Int(seconds.rounded())
        return String(format: "%d:%02d", s / 60, s % 60)
    }

    static func coordinate(_ lat: Double?, _ lon: Double?) -> String? {
        guard let lat, let lon else { return nil }
        return String(format: "%.5f, %.5f", lat, lon)
    }

    /// Colours are CSS hex strings (#rgb or #rrggbb); nil for anything else.
    static func rgb(hex: String?) -> (r: Double, g: Double, b: Double)? {
        guard var h = hex?.trimmingCharacters(in: .whitespaces), h.hasPrefix("#") else { return nil }
        h.removeFirst()
        if h.count == 3 { h = h.map { "\($0)\($0)" }.joined() }
        guard h.count == 6, let v = Int(h, radix: 16) else { return nil }
        return (Double((v >> 16) & 0xFF) / 255, Double((v >> 8) & 0xFF) / 255, Double(v & 0xFF) / 255)
    }

    /// Whether text on this colour should be dark (white is hard to read on yellow).
    static func needsDarkText(hex: String?) -> Bool {
        guard let c = rgb(hex: hex) else { return false }
        return Contrast.needsDarkText(r: c.r, g: c.g, b: c.b)
    }

    static func hex(r: Double, g: Double, b: Double) -> String {
        String(format: "#%02x%02x%02x", Int((r * 255).rounded()), Int((g * 255).rounded()), Int((b * 255).rounded()))
    }
}
