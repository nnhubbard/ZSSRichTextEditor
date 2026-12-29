import Foundation

/// Turns what a user typed into a link target that is safe to put in an `href`.
public enum LinkNormalizer {
    /// Schemes a link may use. Anything else, notably `javascript:` and `data:`, is rejected.
    public static let allowedSchemes: Set<String> = ["http", "https", "mailto", "tel", "sms"]

    /// Returns a normalized link target, or `nil` if the input is empty or not allowed.
    ///
    /// - `example.com` becomes `https://example.com`
    /// - `someone@example.com` becomes `mailto:someone@example.com`
    /// - `//example.com` becomes `https://example.com`
    /// - fragments (`#top`) and paths (`/about`, `./a.html`) are kept as typed so they resolve against the base URL
    public static func normalize(_ input: String) -> String? {
        let trimmed = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, isFreeOfAmbiguousCharacters(trimmed) else { return nil }

        // Protocol-relative (`//host/path`) would otherwise pass as a path and point anywhere.
        if trimmed.hasPrefix("//") {
            let rest = trimmed.dropFirst(2)
            return rest.isEmpty || rest.contains(where: \.isWhitespace) ? nil : "https:" + trimmed
        }

        if trimmed.hasPrefix("#") || trimmed.hasPrefix("/") || trimmed.hasPrefix("./") || trimmed.hasPrefix("../") {
            return trimmed
        }

        if let scheme = scheme(of: trimmed) {
            return allowedSchemes.contains(scheme) ? trimmed : nil
        }

        if trimmed.wholeMatch(of: /[^\s@]+@[^\s@]+\.[^\s@]+/) != nil {
            return "mailto:" + trimmed
        }

        guard !trimmed.contains(where: \.isWhitespace) else { return nil }
        return "https://" + trimmed
    }

    /// URL parsers treat `\` as `/` and silently drop tabs and newlines, so `/\evil.com` or
    /// `/<tab>/evil.com` would resolve to another host. Such input is never a legitimate link.
    static func isFreeOfAmbiguousCharacters(_ string: String) -> Bool {
        !string.unicodeScalars.contains { $0 == "\\" || CharacterSet.controlCharacters.contains($0) }
    }

    /// The lowercased URL scheme, if the string starts with one (`scheme:`), per RFC 3986.
    /// `localhost:8080` style host:port strings are not treated as schemes.
    static func scheme(of string: String) -> String? {
        guard let match = string.prefixMatch(of: /([A-Za-z][A-Za-z0-9+.\-]*):(.?)/) else { return nil }
        let candidate = match.1.lowercased()
        // "example.com:8080" or "localhost:3000": a port follows, so this is a host, not a scheme.
        if let next = match.2.first, next.isNumber, !allowedSchemes.contains(candidate) {
            return nil
        }
        return candidate
    }
}
