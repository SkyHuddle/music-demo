import Foundation

/// Log categories. Every line carries `cat=<rawValue>`.
enum LogCategory: String, Sendable, CaseIterable {
    case app, scene, player, playerError = "player_error", queue, audio, resume, remote, nowPlaying = "nowplaying"
    case search, coverage, settings
}

struct LogField: Sendable, Equatable {
    let key: String
    let value: String
}

struct LogEntry: Identifiable, Sendable {
    let id: Int
    let date: Date
    let line: String
}

/// Single-line `key=value` formatting so the exported log can be grepped/awk'd directly:
///
///     2026-12-02T10:11:12.345Z up=1234.567 cat=player ev=state state=paused video=dQw4w9WgXcQ scene=background
///
/// Values containing whitespace, `"`, `=` or nothing at all are double-quoted with `\"`, `\n`
/// escaping. `up=` is seconds since boot (monotonic) for precise intervals across wall-clock jumps.
enum LogFormat {

    static let timestampStyle = Date.ISO8601FormatStyle(includingFractionalSeconds: true)

    static func line(date: Date, uptime: TimeInterval, category: LogCategory, event: String, fields: [LogField]) -> String {
        var parts: [String] = [
            timestampStyle.format(date),
            "up=" + String(format: "%.3f", uptime),
            "cat=" + category.rawValue,
            "ev=" + quoteIfNeeded(event),
        ]
        for field in fields {
            parts.append(sanitizeKey(field.key) + "=" + quoteIfNeeded(field.value))
        }
        return parts.joined(separator: " ")
    }

    static func quoteIfNeeded(_ value: String) -> String {
        let needsQuotes = value.isEmpty || value.contains { $0.isWhitespace || $0 == "\"" || $0 == "=" || $0 == "\\" }
        guard needsQuotes else { return value }
        let escaped = value
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")
            .replacingOccurrences(of: "\n", with: "\\n")
            .replacingOccurrences(of: "\r", with: "\\r")
        return "\"" + escaped + "\""
    }

    /// Keys are code-defined, but keep them grep-safe anyway.
    static func sanitizeKey(_ key: String) -> String {
        let cleaned = String(key.map { $0.isLetter || $0.isNumber || $0 == "_" ? $0 : "_" })
        return cleaned.isEmpty ? "_" : cleaned
    }

    /// Bool formatting used throughout the log.
    static func flag(_ value: Bool) -> String { value ? "true" : "false" }

    static func optional(_ value: String?) -> String { value ?? "nil" }

    static func seconds(_ value: Double) -> String { String(format: "%.3f", value) }
}
