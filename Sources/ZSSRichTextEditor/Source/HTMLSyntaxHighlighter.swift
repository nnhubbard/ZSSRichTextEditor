import Foundation

/// Finds the parts of an HTML document to color in the source view.
enum HTMLSyntaxHighlighter {
    enum Kind: Equatable, Sendable {
        case tag, attributeName, attributeValue, comment, entity, doctype
    }

    struct Token: Equatable, Sendable {
        var kind: Kind
        /// UTF-16 range, ready for `NSAttributedString`.
        var range: NSRange
    }

    private static let markup = try! NSRegularExpression(
        pattern: #"<!--[\s\S]*?(?:-->|$)|<![^>]*>?|</?[A-Za-z][^>]*>?"#
    )
    private static let tagName = try! NSRegularExpression(pattern: #"^</?[A-Za-z][\w:.-]*"#)
    private static let attribute = try! NSRegularExpression(
        pattern: #"([^\s"'<>/=]+)(?:\s*=\s*("[^"]*"?|'[^']*'?|[^\s"'=<>`]+))?"#
    )
    private static let entity = try! NSRegularExpression(pattern: #"&(?:#[0-9]+|#[xX][0-9a-fA-F]+|[A-Za-z][A-Za-z0-9]*);"#)

    static func tokens(in html: String) -> [Token] {
        let text = html as NSString
        var tokens: [Token] = []

        for match in markup.matches(in: html, range: NSRange(location: 0, length: text.length)) {
            let range = match.range
            let piece = text.substring(with: range)
            if piece.hasPrefix("<!--") {
                tokens.append(Token(kind: .comment, range: range))
                continue
            }
            if piece.hasPrefix("<!") {
                tokens.append(Token(kind: .doctype, range: range))
                continue
            }
            tokens.append(contentsOf: tagTokens(in: text, tag: range))
        }

        // Entities count only outside markup. Both lists are in document order, so walk them together.
        let markupRanges = markup.matches(in: html, range: NSRange(location: 0, length: text.length)).map(\.range)
        var nextMarkup = 0
        for match in entity.matches(in: html, range: NSRange(location: 0, length: text.length)) {
            while nextMarkup < markupRanges.count, NSMaxRange(markupRanges[nextMarkup]) <= match.range.location {
                nextMarkup += 1
            }
            let insideMarkup = nextMarkup < markupRanges.count && markupRanges[nextMarkup].location < NSMaxRange(match.range)
            if !insideMarkup { tokens.append(Token(kind: .entity, range: match.range)) }
        }

        return tokens.sorted { $0.range.location < $1.range.location }
    }

    private static func tagTokens(in text: NSString, tag range: NSRange) -> [Token] {
        guard let name = tagName.firstMatch(in: text as String, range: range) else { return [] }
        var tokens = [Token(kind: .tag, range: name.range)]

        let bodyStart = NSMaxRange(name.range)
        var bodyEnd = NSMaxRange(range)
        let closing = text.substring(with: range).hasSuffix("/>") ? 2 : text.substring(with: range).hasSuffix(">") ? 1 : 0
        bodyEnd -= closing
        if closing > 0 {
            tokens.append(Token(kind: .tag, range: NSRange(location: bodyEnd, length: closing)))
        }
        guard bodyEnd > bodyStart else { return tokens }

        for match in attribute.matches(in: text as String, range: NSRange(location: bodyStart, length: bodyEnd - bodyStart)) {
            tokens.append(Token(kind: .attributeName, range: match.range(at: 1)))
            let value = match.range(at: 2)
            if value.location != NSNotFound {
                tokens.append(Token(kind: .attributeValue, range: value))
            }
        }
        return tokens.sorted { $0.range.location < $1.range.location }
    }
}
