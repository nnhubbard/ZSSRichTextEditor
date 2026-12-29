import Testing
import UIKit
@testable import ZSSRichTextEditor

@Suite("LinkNormalizer")
struct LinkNormalizerTests {
    @Test(arguments: [
        ("example.com", "https://example.com"),
        ("  example.com/path?q=1  ", "https://example.com/path?q=1"),
        ("https://example.com", "https://example.com"),
        ("HTTP://example.com", "HTTP://example.com"),
        ("someone@example.com", "mailto:someone@example.com"),
        ("mailto:someone@example.com", "mailto:someone@example.com"),
        ("tel:5551234", "tel:5551234"),
        ("localhost:3000", "https://localhost:3000"),
        ("example.com:8080/a", "https://example.com:8080/a"),
        ("#section", "#section"),
        ("//example.com/a", "https://example.com/a"),
        ("/about", "/about"),
        ("../up.html", "../up.html"),
    ])
    func normalizesAllowedLinks(input: String, expected: String) {
        #expect(LinkNormalizer.normalize(input) == expected)
    }

    @Test(arguments: [
        "", "   ", "javascript:alert(1)", "JavaScript:alert(1)", "data:text/html,<script>",
        "vbscript:x", "file:///etc/passwd", "two words", "line\nbreak", "//", "// evil",
    ])
    func rejectsUnsafeOrInvalidLinks(input: String) {
        #expect(LinkNormalizer.normalize(input) == nil)
    }
}

@Suite("RichTextToken")
struct RichTextTokenTests {
    @Test func parsesHashtagsAndMentions() {
        #expect(RichTextToken(precedingCaret: "#swift") == RichTextToken(kind: .hashtag, word: "swift"))
        #expect(RichTextToken(precedingCaret: "@nic_h") == RichTextToken(kind: .mention, word: "nic_h"))
        #expect(RichTextToken(precedingCaret: "#café")?.word == "café")
        #expect(RichTextToken(precedingCaret: "@nic")?.text == "@nic")
    }

    @Test func barePrefixIsATokenWithAnEmptyWord() {
        #expect(RichTextToken(precedingCaret: "#") == RichTextToken(kind: .hashtag, word: ""))
        #expect(RichTextToken(precedingCaret: "@") == RichTextToken(kind: .mention, word: ""))
    }

    @Test(arguments: ["", "word", "a@b.com", "(#tag", "#tag!", "C#", "##", "@@"])
    func ignoresOtherText(token: String) {
        #expect(RichTextToken(precedingCaret: token) == nil)
    }
}

@Suite("CSSColor")
struct CSSColorTests {
    @Test func formatsOpaqueColorsAsHex() {
        #expect(CSSColor.string(from: UIColor(red: 1, green: 0, blue: 0, alpha: 1)) == "#ff0000")
        #expect(CSSColor.string(from: UIColor(white: 1, alpha: 1)) == "#ffffff")
    }

    @Test func formatsTranslucentColorsAsRGBA() {
        #expect(CSSColor.string(from: UIColor(red: 0, green: 0, blue: 1, alpha: 0.5)) == "rgba(0, 0, 255, 0.5)")
    }

    @Test(arguments: ["#f00", "#FF0000", "rgb(255, 0, 0)", "rgba(255, 0, 0, 1)", "rgb(255 0 0)"])
    func parsesCSSColors(css: String) throws {
        let color = try #require(CSSColor.color(from: css))
        #expect(CSSColor.string(from: color) == "#ff0000")
    }

    @Test func rejectsUnknownColors() {
        #expect(CSSColor.color(from: "red") == nil)
        #expect(CSSColor.color(from: "#12345") == nil)
    }
}

@Suite("EditorMessage")
struct EditorMessageTests {
    @Test func decodesContent() throws {
        let body: [String: Any] = [
            "type": "content", "html": "<p>Hi</p>", "text": "Hi", "token": "#hi", "generation": 2, "isFromSetHTML": true,
        ]
        #expect(try EditorMessage(body: body) == .content(html: "<p>Hi</p>", text: "Hi", token: "#hi", generation: 2, isFromSetHTML: true))
    }

    @Test func decodesFocus() throws {
        #expect(try EditorMessage(body: ["type": "focus", "isFocused": true]) == .focus(isFocused: true))
    }

    @Test func decodesState() throws {
        let body: [String: Any] = [
            "type": "state",
            "state": [
                "bold": true, "italic": false, "alignment": "center", "block": "h2",
                "link": ["href": "https://example.com", "title": "Example"],
                "image": NSNull(), "selectedText": "abc", "canUndo": true,
            ] as [String: Any],
        ]
        guard case .state(let state) = try EditorMessage(body: body) else {
            Issue.record("Expected a state message")
            return
        }
        #expect(state.isBold)
        #expect(!state.isItalic)
        #expect(state.alignment == .center)
        #expect(state.blockStyle == .heading2)
        #expect(state.link == FormattingState.Link(href: "https://example.com", title: "Example"))
        #expect(state.image == nil)
        #expect(state.selectedText == "abc")
        #expect(state.canUndo)
    }

    @Test func toleratesUnknownBlockAndAlignment() throws {
        let body: [String: Any] = ["type": "state", "state": ["block": "div", "alignment": "start"]]
        guard case .state(let state) = try EditorMessage(body: body) else {
            Issue.record("Expected a state message")
            return
        }
        #expect(state.blockStyle == nil)
        #expect(state.alignment == .left)
    }

    @Test func rejectsMalformedMessages() {
        #expect(throws: (any Error).self) { try EditorMessage(body: "not an object") }
        #expect(throws: (any Error).self) { try EditorMessage(body: ["type": "unknown"]) }
        #expect(throws: (any Error).self) { try EditorMessage(body: ["type": "content"]) }
    }
}
