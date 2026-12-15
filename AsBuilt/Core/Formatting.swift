import Foundation

enum Format {
    private static let isoFractional: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f
    }()
    private static let iso: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime]
        return f
    }()
    private static let dayOnly: DateFormatter = {
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .gregorian)
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()

    /// Parses the server's ISO-8601 timestamps (with or without milliseconds) and plain yyyy-MM-dd dates.
    static func date(_ s: String?) -> Date? {
        guard let s, !s.isEmpty else { return nil }
        return isoFractional.date(from: s) ?? iso.date(from: s) ?? dayOnly.date(from: String(s.prefix(10)))
    }

    static func day(_ s: String?) -> String {
        guard let d = date(s) else { return "—" }
        return d.formatted(date: .abbreviated, time: .omitted)
    }

    static func dateTime(_ s: String?) -> String {
        guard let d = date(s) else { return "—" }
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

    /// The server's colours are CSS hex strings (#rgb or #rrggbb); nil for anything else.
    static func rgb(hex: String?) -> (r: Double, g: Double, b: Double)? {
        guard var h = hex?.trimmingCharacters(in: .whitespaces), h.hasPrefix("#") else { return nil }
        h.removeFirst()
        if h.count == 3 { h = h.map { "\($0)\($0)" }.joined() }
        guard h.count == 6, let v = Int(h, radix: 16) else { return nil }
        return (Double((v >> 16) & 0xFF) / 255, Double((v >> 8) & 0xFF) / 255, Double(v & 0xFF) / 255)
    }
}
