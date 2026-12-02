import Foundation

/// Parses YouTube `contentDetails.duration` values (ISO 8601 durations such as `PT4M13S`,
/// `PT1H2M`, `P1DT2H`, `P0D` for live streams).
enum ISO8601Duration {

    /// Total seconds, or nil if the string is not a valid ISO 8601 duration.
    /// Years and months are approximated (365 / 30 days); YouTube does not use them for videos.
    static func seconds(from string: String) -> Int? {
        var chars = Substring(string.uppercased())
        guard chars.first == "P" else { return nil }
        chars = chars.dropFirst()
        guard !chars.isEmpty else { return nil }

        var total: Double = 0
        var inTimePart = false
        var number = ""
        var sawComponent = false
        var sawTimeComponent = false

        for ch in chars {
            if ch == "T" {
                guard !inTimePart, number.isEmpty else { return nil }
                inTimePart = true
                continue
            }
            if ch.isNumber || ch == "." || ch == "," {
                number.append(ch == "," ? "." : ch)
                continue
            }
            guard let value = Double(number) else { return nil }
            number = ""
            let multiplier: Double
            switch (inTimePart, ch) {
            case (false, "Y"): multiplier = 365 * 86_400
            case (false, "M"): multiplier = 30 * 86_400
            case (false, "W"): multiplier = 7 * 86_400
            case (false, "D"): multiplier = 86_400
            case (true, "H"): multiplier = 3_600
            case (true, "M"): multiplier = 60
            case (true, "S"): multiplier = 1
            default: return nil
            }
            total += value * multiplier
            sawComponent = true
            if inTimePart { sawTimeComponent = true }
        }
        // Trailing digits without a designator, "P"/"PT" with nothing after them, or a "T" with no
        // time component after it are invalid.
        guard number.isEmpty, sawComponent, !inTimePart || sawTimeComponent else { return nil }
        return Int(total.rounded())
    }

    /// "3:07", "1:02:03". Returns "live" for 0 (YouTube reports P0D for live streams).
    static func clockString(seconds: Int) -> String {
        guard seconds > 0 else { return "live" }
        let h = seconds / 3_600
        let m = (seconds % 3_600) / 60
        let s = seconds % 60
        if h > 0 {
            return String(format: "%d:%02d:%02d", h, m, s)
        }
        return String(format: "%d:%02d", m, s)
    }
}
