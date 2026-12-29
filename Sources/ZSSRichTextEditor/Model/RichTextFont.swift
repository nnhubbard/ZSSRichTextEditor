import Foundation

/// A font choice offered by the toolbar's font menu.
public struct RichTextFont: Hashable, Sendable, Identifiable {
    /// The name shown in the menu.
    public var name: String
    /// The CSS `font-family` value applied to the selection.
    public var cssFamily: String

    public var id: String { cssFamily }

    public init(name: String, cssFamily: String) {
        self.name = name
        self.cssFamily = cssFamily
    }

    public static let system = RichTextFont(name: "System", cssFamily: "-apple-system, sans-serif")
    public static let georgia = RichTextFont(name: "Georgia", cssFamily: "Georgia, serif")
    public static let palatino = RichTextFont(name: "Palatino", cssFamily: "Palatino, 'Book Antiqua', serif")
    public static let timesNewRoman = RichTextFont(name: "Times New Roman", cssFamily: "'Times New Roman', Times, serif")
    public static let trebuchet = RichTextFont(name: "Trebuchet", cssFamily: "'Trebuchet MS', Helvetica, sans-serif")
    public static let verdana = RichTextFont(name: "Verdana", cssFamily: "Verdana, Geneva, sans-serif")
    public static let courierNew = RichTextFont(name: "Courier New", cssFamily: "'Courier New', Courier, monospace")

    /// The fonts the original ZSSRichTextEditor offered, with the system font in place of Arial.
    public static let defaults: [RichTextFont] = [
        .system, .georgia, .palatino, .timesNewRoman, .trebuchet, .verdana, .courierNew,
    ]
}
