import Foundation

extension Duration {
    /// Duration as fractional seconds (Duration.components: seconds + attoseconds).
    var inSeconds: Double {
        let c = components
        return Double(c.seconds) + Double(c.attoseconds) / 1e18
    }
}
