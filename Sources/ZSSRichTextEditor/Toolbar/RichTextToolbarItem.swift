import Foundation

/// A control in the editor toolbar. Choose and order them with ``SwiftUICore/View/richTextToolbar(_:)``.
public enum RichTextToolbarItem: String, CaseIterable, Identifiable, Sendable {
    case bold, italic, underline, strikethrough
    case `subscript`, superscript
    case removeFormat
    /// A menu of fonts; see ``SwiftUICore/View/richTextFonts(_:)``.
    case font
    /// A menu of paragraph, headings 1–6, quote and preformatted text.
    case blockStyle
    /// A menu of left, center, right and justified alignment.
    case alignment
    case undo, redo
    case orderedList, unorderedList
    case indent, outdent
    /// Inserts, edits or removes a link.
    case link
    /// Links the selected text to itself.
    case quickLink
    /// Inserts or edits an image from a URL or the photo library.
    case image
    case horizontalRule
    case textColor, backgroundColor
    /// Switches between the editor and its HTML source.
    case source

    public var id: String { rawValue }

    /// Every item, in the original ZSSRichTextEditor order.
    public static let standard: [RichTextToolbarItem] = [
        .bold, .italic, .underline, .strikethrough, .subscript, .superscript, .removeFormat,
        .font, .blockStyle, .alignment, .undo, .redo,
        .unorderedList, .orderedList, .indent, .outdent,
        .link, .quickLink, .image, .horizontalRule,
        .textColor, .backgroundColor, .source,
    ]

    /// A compact set for short-form text like comments.
    public static let compact: [RichTextToolbarItem] = [
        .bold, .italic, .underline, .unorderedList, .orderedList, .link,
    ]

    var title: String {
        switch self {
        case .bold: String(localized: "Bold", bundle: .module)
        case .italic: String(localized: "Italic", bundle: .module)
        case .underline: String(localized: "Underline", bundle: .module)
        case .strikethrough: String(localized: "Strikethrough", bundle: .module)
        case .subscript: String(localized: "Subscript", bundle: .module)
        case .superscript: String(localized: "Superscript", bundle: .module)
        case .removeFormat: String(localized: "Clear Formatting", bundle: .module)
        case .font: String(localized: "Font", bundle: .module)
        case .blockStyle: String(localized: "Paragraph Style", bundle: .module)
        case .alignment: String(localized: "Alignment", bundle: .module)
        case .undo: String(localized: "Undo", bundle: .module)
        case .redo: String(localized: "Redo", bundle: .module)
        case .orderedList: String(localized: "Numbered List", bundle: .module)
        case .unorderedList: String(localized: "Bulleted List", bundle: .module)
        case .indent: String(localized: "Indent", bundle: .module)
        case .outdent: String(localized: "Outdent", bundle: .module)
        case .link: String(localized: "Link", bundle: .module)
        case .quickLink: String(localized: "Quick Link", bundle: .module)
        case .image: String(localized: "Image", bundle: .module)
        case .horizontalRule: String(localized: "Horizontal Rule", bundle: .module)
        case .textColor: String(localized: "Text Color", bundle: .module)
        case .backgroundColor: String(localized: "Highlight Color", bundle: .module)
        case .source: String(localized: "HTML Source", bundle: .module)
        }
    }

    var systemImage: String {
        switch self {
        case .bold: "bold"
        case .italic: "italic"
        case .underline: "underline"
        case .strikethrough: "strikethrough"
        case .subscript: "textformat.subscript"
        case .superscript: "textformat.superscript"
        case .removeFormat: "eraser"
        case .font: "textformat"
        case .blockStyle: "paragraphsign"
        case .alignment: "text.alignleft"
        case .undo: "arrow.uturn.backward"
        case .redo: "arrow.uturn.forward"
        case .orderedList: "list.number"
        case .unorderedList: "list.bullet"
        case .indent: "increase.indent"
        case .outdent: "decrease.indent"
        case .link: "link"
        case .quickLink: "link.badge.plus"
        case .image: "photo"
        case .horizontalRule: "minus"
        case .textColor: "paintpalette"
        case .backgroundColor: "highlighter"
        case .source: "chevron.left.forwardslash.chevron.right"
        }
    }
}

public extension Array where Element == RichTextToolbarItem {
    /// Every item: `.richTextToolbar(.standard)`.
    static var standard: Self { RichTextToolbarItem.standard }
    /// A compact set for short-form text: `.richTextToolbar(.compact)`.
    static var compact: Self { RichTextToolbarItem.compact }
}

extension FormattingState.BlockStyle {
    var title: String {
        switch self {
        case .paragraph: String(localized: "Paragraph", bundle: .module)
        case .heading1: String(localized: "Heading 1", bundle: .module)
        case .heading2: String(localized: "Heading 2", bundle: .module)
        case .heading3: String(localized: "Heading 3", bundle: .module)
        case .heading4: String(localized: "Heading 4", bundle: .module)
        case .heading5: String(localized: "Heading 5", bundle: .module)
        case .heading6: String(localized: "Heading 6", bundle: .module)
        case .blockquote: String(localized: "Quote", bundle: .module)
        case .preformatted: String(localized: "Preformatted", bundle: .module)
        }
    }
}

extension FormattingState.TextAlignment {
    var title: String {
        switch self {
        case .left: String(localized: "Align Left", bundle: .module)
        case .center: String(localized: "Center", bundle: .module)
        case .right: String(localized: "Align Right", bundle: .module)
        case .justify: String(localized: "Justify", bundle: .module)
        }
    }

    var systemImage: String {
        switch self {
        case .left: "text.alignleft"
        case .center: "text.aligncenter"
        case .right: "text.alignright"
        case .justify: "text.justify"
        }
    }
}
