import Foundation

/// The formatting at the current selection, reported by the editor whenever the selection moves.
public struct FormattingState: Equatable, Sendable, Decodable {
    public struct Link: Equatable, Sendable, Decodable {
        public var href: String
        public var title: String
    }

    public struct Image: Equatable, Sendable, Decodable {
        public var src: String
        public var alt: String
    }

    public var isBold = false
    public var isItalic = false
    public var isUnderlined = false
    public var isStrikethrough = false
    public var isSubscript = false
    public var isSuperscript = false
    public var isOrderedList = false
    public var isUnorderedList = false
    public var alignment: TextAlignment = .left
    public var blockStyle: BlockStyle?
    /// CSS color of the text at the selection, e.g. `rgb(0, 0, 0)`.
    public var textColor = ""
    /// CSS background color behind the selection, or empty if transparent.
    public var backgroundColor = ""
    public var fontFamily = ""
    /// The link the selection is inside, if any.
    public var link: Link?
    /// The image the user tapped, if any.
    public var image: Image?
    public var selectedText = ""
    public var canUndo = false
    public var canRedo = false

    public init() {}

    enum CodingKeys: String, CodingKey {
        case isBold = "bold", isItalic = "italic", isUnderlined = "underline"
        case isStrikethrough = "strikethrough", isSubscript = "subscript", isSuperscript = "superscript"
        case isOrderedList = "orderedList", isUnorderedList = "unorderedList"
        case alignment, blockStyle = "block", textColor, backgroundColor, fontFamily
        case link, image, selectedText, canUndo, canRedo
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        isBold = try c.decodeIfPresent(Bool.self, forKey: .isBold) ?? false
        isItalic = try c.decodeIfPresent(Bool.self, forKey: .isItalic) ?? false
        isUnderlined = try c.decodeIfPresent(Bool.self, forKey: .isUnderlined) ?? false
        isStrikethrough = try c.decodeIfPresent(Bool.self, forKey: .isStrikethrough) ?? false
        isSubscript = try c.decodeIfPresent(Bool.self, forKey: .isSubscript) ?? false
        isSuperscript = try c.decodeIfPresent(Bool.self, forKey: .isSuperscript) ?? false
        isOrderedList = try c.decodeIfPresent(Bool.self, forKey: .isOrderedList) ?? false
        isUnorderedList = try c.decodeIfPresent(Bool.self, forKey: .isUnorderedList) ?? false
        alignment = (try? c.decodeIfPresent(TextAlignment.self, forKey: .alignment)) ?? .left
        blockStyle = (try c.decodeIfPresent(String.self, forKey: .blockStyle)).flatMap(BlockStyle.init(rawValue:))
        textColor = try c.decodeIfPresent(String.self, forKey: .textColor) ?? ""
        backgroundColor = try c.decodeIfPresent(String.self, forKey: .backgroundColor) ?? ""
        fontFamily = try c.decodeIfPresent(String.self, forKey: .fontFamily) ?? ""
        link = try c.decodeIfPresent(Link.self, forKey: .link)
        image = try c.decodeIfPresent(Image.self, forKey: .image)
        selectedText = try c.decodeIfPresent(String.self, forKey: .selectedText) ?? ""
        canUndo = try c.decodeIfPresent(Bool.self, forKey: .canUndo) ?? false
        canRedo = try c.decodeIfPresent(Bool.self, forKey: .canRedo) ?? false
    }
}

public extension FormattingState {
    enum TextAlignment: String, Sendable, Decodable, CaseIterable {
        case left, center, right, justify
    }

    /// Block-level formats the editor can apply with `formatBlock`.
    enum BlockStyle: String, Sendable, CaseIterable, Identifiable {
        case paragraph = "p"
        case heading1 = "h1", heading2 = "h2", heading3 = "h3"
        case heading4 = "h4", heading5 = "h5", heading6 = "h6"
        case blockquote
        case preformatted = "pre"

        public var id: String { rawValue }
    }
}
