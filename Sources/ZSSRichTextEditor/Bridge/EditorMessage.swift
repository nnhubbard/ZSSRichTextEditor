import Foundation

/// A message posted by `editor.js` through `window.webkit.messageHandlers.zss`.
enum EditorMessage: Equatable, Sendable {
    /// `generation` echoes the latest `setHTML`; `isFromSetHTML` marks the update `setHTML` itself posts.
    case content(html: String, text: String, token: String, generation: Int, isFromSetHTML: Bool)
    case state(FormattingState)
    case focus(isFocused: Bool)

    enum DecodingError: Error {
        case notAnObject
    }

    /// Decodes a `WKScriptMessage.body`, which WebKit hands over as Foundation objects.
    init(body: Any) throws {
        guard JSONSerialization.isValidJSONObject(body) else { throw DecodingError.notAnObject }
        let data = try JSONSerialization.data(withJSONObject: body)
        self = try JSONDecoder().decode(Self.self, from: data)
    }
}

extension EditorMessage: Decodable {
    private enum CodingKeys: String, CodingKey {
        case type, html, text, token, state, isFocused, generation, isFromSetHTML
    }

    init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        switch try c.decode(String.self, forKey: .type) {
        case "content":
            self = .content(
                html: try c.decode(String.self, forKey: .html),
                text: try c.decode(String.self, forKey: .text),
                token: try c.decodeIfPresent(String.self, forKey: .token) ?? "",
                generation: try c.decodeIfPresent(Int.self, forKey: .generation) ?? 0,
                isFromSetHTML: try c.decodeIfPresent(Bool.self, forKey: .isFromSetHTML) ?? false
            )
        case "state":
            self = .state(try c.decode(FormattingState.self, forKey: .state))
        case "focus":
            self = .focus(isFocused: try c.decode(Bool.self, forKey: .isFocused))
        case let other:
            throw Swift.DecodingError.dataCorruptedError(
                forKey: .type, in: c, debugDescription: "Unknown editor message type \(other)"
            )
        }
    }
}
