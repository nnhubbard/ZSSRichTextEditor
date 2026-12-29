import Foundation

/// A `#hashtag` or `@mention` the user is typing at the caret.
///
/// Observe ``RichTextEditorController/activeToken`` to drive autocomplete, then call
/// ``RichTextEditorController/replaceActiveToken(with:)`` to complete it.
public struct RichTextToken: Equatable, Hashable, Sendable {
    public enum Kind: Sendable, Hashable {
        case hashtag
        case mention
    }

    public var kind: Kind
    /// The word without its `#` or `@` prefix. Empty right after the prefix is typed,
    /// so autocomplete can offer every suggestion as soon as the user types `#` or `@`.
    public var word: String

    /// The token as typed, including its prefix.
    public var text: String {
        (kind == .hashtag ? "#" : "@") + word
    }

    public init(kind: Kind, word: String) {
        self.kind = kind
        self.word = word
    }

    /// Parses the run of non-whitespace characters immediately before the caret.
    init?(precedingCaret token: String) {
        if let match = token.wholeMatch(of: /#(\w*)/) {
            self.init(kind: .hashtag, word: String(match.1))
        } else if let match = token.wholeMatch(of: /@(\w*)/) {
            self.init(kind: .mention, word: String(match.1))
        } else {
            return nil
        }
    }
}
