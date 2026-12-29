import UIKit

/// Converts between UIKit colors and the CSS color strings the editor uses.
enum CSSColor {
    /// `#rrggbb`, or `rgba(r, g, b, a)` when the color is translucent. Resolved in sRGB for the given traits.
    static func string(from color: UIColor, traits: UITraitCollection = .current) -> String {
        let resolved = color.resolvedColor(with: traits)
        var red: CGFloat = 0, green: CGFloat = 0, blue: CGFloat = 0, alpha: CGFloat = 0
        guard resolved.getRed(&red, green: &green, blue: &blue, alpha: &alpha) else { return "#000000" }
        let r = channel(red), g = channel(green), b = channel(blue)
        if alpha < 0.999 {
            let a = (alpha * 1000).rounded() / 1000
            return "rgba(\(r), \(g), \(b), \(a))"
        }
        return String(format: "#%02x%02x%02x", r, g, b)
    }

    /// Parses `#rgb`, `#rrggbb`, `rgb(...)` and `rgba(...)` as produced by `getComputedStyle`.
    static func color(from css: String) -> UIColor? {
        let value = css.trimmingCharacters(in: .whitespaces).lowercased()

        if value.hasPrefix("#") {
            var hex = String(value.dropFirst())
            if hex.count == 3 { hex = hex.map { "\($0)\($0)" }.joined() }
            guard hex.count == 6, let number = UInt32(hex, radix: 16) else { return nil }
            return UIColor(
                red: CGFloat((number >> 16) & 0xff) / 255,
                green: CGFloat((number >> 8) & 0xff) / 255,
                blue: CGFloat(number & 0xff) / 255,
                alpha: 1
            )
        }

        guard let match = value.wholeMatch(of: /rgba?\(([^)]*)\)/) else { return nil }
        let parts = match.1.split(whereSeparator: { $0 == "," || $0 == " " || $0 == "/" }).compactMap { Double($0) }
        guard parts.count == 3 || parts.count == 4 else { return nil }
        return UIColor(
            red: parts[0] / 255,
            green: parts[1] / 255,
            blue: parts[2] / 255,
            alpha: parts.count == 4 ? parts[3] : 1
        )
    }

    private static func channel(_ value: CGFloat) -> Int {
        Int((min(max(value, 0), 1) * 255).rounded())
    }
}
