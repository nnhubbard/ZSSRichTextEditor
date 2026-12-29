import Testing
import WebKit
@testable import ZSSRichTextEditor

/// Drives the real editor page in a headless `WebPage`.
@Suite("Editor bridge", .serialized, .timeLimit(.minutes(1)))
struct EditorBridgeTests {
    @Test(arguments: [
        #"<p>She said "hi" and 'bye'</p>"#,
        "<p>Curly “quotes” and ‘apostrophes’ survive</p>",
        #"<p>Back\slash \n and \" escapes</p>"#,
        "<p>Line\u{2028}separator and emoji 👩🏽‍💻</p>",
        "<p>&lt;/script&gt;&lt;script&gt;alert(1)&lt;/script&gt;</p>",
        "<p>Multiple</p><p>paragraphs</p>",
    ])
    func htmlRoundTripsUnchanged(html: String) async throws {
        let editor = RichTextEditorController(html: html)
        #expect(try await editor.currentHTML() == html)
    }

    @Test func emptyEditorReportsEmptyHTML() async throws {
        let editor = RichTextEditorController()
        #expect(try await editor.currentHTML() == "")
        editor.setHTML("<br>")
        #expect(try await editor.currentHTML() == "")
    }

    @Test func scriptsInContentNeverRun() async throws {
        let editor = RichTextEditorController()
        editor.setHTML(#"<img src="missing.png" onerror="document.body.dataset.pwned = 'yes'"><script>document.body.dataset.pwned = 'yes'</script>"#)
        _ = try await editor.currentHTML()
        try await Task.sleep(for: .milliseconds(500))
        #expect(try await editor.evaluate("return document.body.dataset.pwned ?? 'no'") as? String == "no")
    }

    @Test func editorAPIIsHiddenFromPageWorld() async throws {
        let editor = RichTextEditorController()
        _ = try await editor.currentHTML()
        let visible = try await editor.page.callJavaScript("return typeof window.zss", contentWorld: .page) as? String
        #expect(visible == "undefined")
    }

    @Test func boldWrapsSelection() async throws {
        let editor = RichTextEditorController(html: "<p>hello</p>")
        try await editor.select("p")
        editor.perform(.bold)
        #expect(try await editor.currentHTML() == "<p><b>hello</b></p>")
        try await waitUntil { editor.formatting.isBold }
    }

    @Test func headingTogglesBackToParagraph() async throws {
        let editor = RichTextEditorController(html: "<p>title</p>")
        try await editor.select("p")
        editor.perform(.blockStyle(.heading1))
        #expect(try await editor.currentHTML() == "<h1>title</h1>")
        try await waitUntil { editor.formatting.blockStyle == .heading1 }
        editor.perform(.blockStyle(.heading1))
        #expect(try await editor.currentHTML() == "<p>title</p>")
    }

    @Test func textColorUsesInlineCSS() async throws {
        let editor = RichTextEditorController(html: "<p>red</p>")
        try await editor.select("p")
        editor.perform(.textColor("#ff0000"))
        let html = try await editor.currentHTML()
        #expect(html.contains("color: rgb(255, 0, 0)"))
        #expect(!html.contains("<font"))
    }

    @Test func linkWrapsSelectionAndCanBeRemoved() async throws {
        let editor = RichTextEditorController(html: "<p>site</p>")
        try await editor.select("p")
        #expect(editor.setLink(url: "example.com", title: "Example"))
        #expect(try await editor.currentHTML() == #"<p><a href="https://example.com" title="Example">site</a></p>"#)
        try await waitUntil { editor.formatting.link?.href == "https://example.com" }
        editor.perform(.removeLink)
        #expect(try await editor.currentHTML() == "<p>site</p>")
    }

    @Test func unsafeLinksAreRejected() async throws {
        let editor = RichTextEditorController(html: "<p>site</p>")
        try await editor.select("p")
        #expect(!editor.setLink(url: "javascript:alert(1)"))
        #expect(try await editor.currentHTML() == "<p>site</p>")
    }

    @Test func linkTextIsEscapedWhenInsertedAtCaret() async throws {
        let editor = RichTextEditorController(html: "<p>x</p>")
        try await editor.placeCaret(after: "p")
        editor.setLink(url: "example.com", title: #"<b>"quoted"</b>"#)
        let html = try await editor.currentHTML()
        #expect(html.contains("&lt;b&gt;"))
        #expect(!html.contains("<b>"))
    }

    @Test func imageIsInsertedAndUpdated() async throws {
        let editor = RichTextEditorController(html: "<p>x</p>")
        try await editor.placeCaret(after: "p")
        editor.setImage(source: "a.png", alt: #"say "cheese""#)
        let html = try await editor.currentHTML()
        #expect(html.contains(#"<img src="a.png" alt="say &quot;cheese&quot;">"#))
    }

    @Test func contentChangesReachSwift() async throws {
        let editor = RichTextEditorController()
        editor.insertHTML("<p>typed</p>")
        try await waitUntil { editor.text.contains("typed") }
        #expect(editor.html.contains("typed"))
    }

    @Test func hashtagAtCaretBecomesActiveTokenAndCanBeReplaced() async throws {
        let editor = RichTextEditorController(html: "<p>hello #sw</p>")
        try await editor.placeCaret(after: "p")
        // Typing is what reports the token, so simulate an input event.
        _ = try await editor.evaluate("document.getElementById('zss-editor').dispatchEvent(new InputEvent('input'))")
        try await waitUntil { editor.activeToken == RichTextToken(kind: .hashtag, word: "sw") }
        editor.replaceActiveToken(with: "<a href=\"/tags/swift\">#swift</a>&nbsp;")
        let html = try await editor.currentHTML()
        #expect(html.contains(#"<a href="/tags/swift">#swift</a>"#))
        #expect(!html.contains("#sw<"))
        #expect(!html.contains("style="))
        #expect(try await editor.currentText().replacing("\u{00A0}", with: " ") == "hello #swift ")
    }

    @Test func typingAPrefixImmediatelyStartsAToken() async throws {
        let editor = RichTextEditorController(html: "<p>x</p>")
        try await editor.placeCaret(after: "p")

        // Type like the keyboard does: insertText fires real input events.
        try await editor.type(" Hi ")
        try await editor.type("#")
        try await waitUntil { editor.activeToken == RichTextToken(kind: .hashtag, word: "") }
        try await editor.type("sw")
        try await waitUntil { editor.activeToken == RichTextToken(kind: .hashtag, word: "sw") }

        editor.replaceActiveToken(with: #"<a href="/tags/swift">#swift</a>&nbsp;"#)
        #expect(try await editor.currentHTML().contains(#"<a href="/tags/swift">#swift</a>"#))
        try await editor.type("x")
        try await waitUntil { editor.activeToken == nil }

        try await editor.type(" @")
        try await waitUntil { editor.activeToken == RichTextToken(kind: .mention, word: "") }
    }

    @Test func emptiedEditorReportsEmptyHTML() async throws {
        let editor = RichTextEditorController(html: "<p>text</p>")
        editor.setHTML("<p><br></p>")
        #expect(try await editor.currentHTML() == "")
    }

    @Test func longSelectionWithEmojiAtCutStillReportsState() async throws {
        // 2047 ASCII characters then an emoji: the 2048-character cap lands inside the surrogate pair.
        let editor = RichTextEditorController(html: "<p><b>" + String(repeating: "a", count: 2047) + "😀b</b></p>")
        try await editor.select("p")
        try await waitUntil { editor.formatting.isBold }
        #expect(editor.formatting.selectedText.count == 2047)
    }

    @Test(arguments: ["<p>Hello</p><p>@bo</p>", "<p>Hello<br>@bo</p>", "<p>Hello😀😀😀@bo</p>"])
    func tokenIsReadWithinTheCurrentLine(html: String) async throws {
        let editor = RichTextEditorController(html: html)
        try await editor.placeCaret(after: "p:last-child")
        _ = try await editor.evaluate("document.getElementById('zss-editor').dispatchEvent(new InputEvent('input'))")
        let expected: RichTextToken? = html.contains("😀") ? nil : RichTextToken(kind: .mention, word: "bo")
        try await Task.sleep(for: .milliseconds(300))
        #expect(editor.activeToken == expected)
    }

    @Test func replaceActiveTokenUsesTheLatestTypedToken() async throws {
        let editor = RichTextEditorController(html: "<p>hi @bo</p>")
        try await editor.placeCaret(after: "p")
        _ = try await editor.evaluate("document.getElementById('zss-editor').dispatchEvent(new InputEvent('input'))")
        try await waitUntil { editor.activeToken?.word == "bo" }
        // The user types one more letter; native hasn't heard about it yet.
        _ = try await editor.evaluate("document.querySelector('#zss-editor p').firstChild.appendData('b')")
        try await editor.placeCaret(after: "p")
        editor.replaceActiveToken(with: "<a href=\"/people/bob\">@bob</a>&nbsp;")
        let text = try await editor.currentText().replacing("\u{00A0}", with: " ")
        #expect(text == "hi @bob ")
    }

    @Test func deletedImageIsNoLongerSelected() async throws {
        let editor = RichTextEditorController(html: #"<p>x<img src="a.png"></p>"#)
        _ = try await editor.evaluate("document.querySelector('#zss-editor img').click()")
        try await waitUntil { editor.formatting.image?.src == "a.png" }
        _ = try await editor.evaluate("document.querySelector('#zss-editor img').remove()")
        try await editor.placeCaret(after: "p")
        editor.setImage(source: "b.png")
        let html = try await editor.currentHTML()
        #expect(html.contains("b.png"))
        #expect(!html.contains("a.png"))
    }

    @Test func setHTMLIsNotRevertedByAPendingTypingUpdate() async throws {
        let editor = RichTextEditorController(html: "<p>old</p>")
        _ = try await editor.currentHTML()
        // An edit schedules a debounced content update; setHTML right after must win.
        editor.insertHTML("<b>typed</b>")
        editor.setHTML("<p>new</p>")
        try await Task.sleep(for: .milliseconds(400))
        #expect(editor.html == "<p>new</p>")
    }

    @Test func setHTMLKeepsTheGivenHTMLRatherThanWebKitsNormalizedCopy() async throws {
        let editor = RichTextEditorController()
        editor.setHTML("<p>a<br/></p>")
        _ = try await editor.currentHTML()
        try await Task.sleep(for: .milliseconds(300))
        #expect(editor.html == "<p>a<br/></p>")
    }

    @Test func editorRecoversWhenThePageIsLost() async throws {
        let editor = RichTextEditorController(html: "<p>keep me</p>", placeholder: "Write")
        _ = try await editor.currentHTML()
        // Simulate the web content process dying: the editor script disappears from the page.
        _ = try await editor.page.callJavaScript("delete window.zss", contentWorld: EditorTemplate.contentWorld)
        editor.insertHTML("")
        #expect(try await editor.currentHTML() == "<p>keep me</p>")
        #expect(editor.isReady)
    }

    @Test func formattedHTMLPutsBlocksOnSeparateLines() async throws {
        let editor = RichTextEditorController(
            html: "<h1>Title</h1><ul><li>one</li><li>two <b>bold</b></li></ul><blockquote><p>quote</p></blockquote>"
        )
        let formatted = try await editor.currentHTML(formatted: true)
        #expect(formatted == """
        <h1>Title</h1>
        <ul>
          <li>one</li>
          <li>two <b>bold</b></li>
        </ul>
        <blockquote>
          <p>quote</p>
        </blockquote>
        """)
    }

    @Test func formattedHTMLLeavesPreformattedTextAlone() async throws {
        let html = "<pre><div>a\n  b</div></pre>"
        let editor = RichTextEditorController(html: html)
        #expect(try await editor.currentHTML(formatted: true) == html)
    }

    @Test func customCSSAndPlaceholderAreAppliedAsText() async throws {
        let editor = RichTextEditorController(placeholder: #"Type "here"</style>"#, customCSS: "p { color: red; }")
        _ = try await editor.currentHTML()
        #expect(try await editor.evaluate("return document.getElementById('zss-custom').textContent") as? String == "p { color: red; }")
        #expect(try await editor.evaluate("return document.getElementById('zss-editor').dataset.placeholder") as? String == #"Type "here"</style>"#)
        #expect(try await editor.evaluate("return document.getElementById('zss-editor').classList.contains('zss-empty')") as? Bool == true)
    }
}

// MARK: - Helpers

extension RichTextEditorController {
    /// Runs JavaScript in the editor's world after all queued commands.
    func evaluate(_ body: String) async throws -> Any? {
        _ = try await currentHTML()
        return try await page.callJavaScript(body, contentWorld: EditorTemplate.contentWorld)
    }

    /// Selects the contents of the first element matching `selector`, as a user would.
    func select(_ selector: String) async throws {
        _ = try await evaluate("""
            // A user taps into the editor before using the toolbar, so focus it first.
            document.getElementById('zss-editor').focus();
            const range = document.createRange();
            range.selectNodeContents(document.querySelector('#zss-editor \(selector)'));
            const selection = getSelection();
            selection.removeAllRanges();
            selection.addRange(range);
            """)
        // selectionchange is delivered asynchronously.
        try await Task.sleep(for: .milliseconds(100))
    }

    /// Types text at the caret the way the keyboard does.
    func type(_ text: String) async throws {
        _ = try await page.callJavaScript(
            "document.execCommand('insertText', false, text)", arguments: ["text": text], contentWorld: EditorTemplate.contentWorld
        )
    }

    func placeCaret(after selector: String) async throws {
        _ = try await evaluate("""
            document.getElementById('zss-editor').focus();
            const range = document.createRange();
            range.selectNodeContents(document.querySelector('#zss-editor \(selector)'));
            range.collapse(false);
            const selection = getSelection();
            selection.removeAllRanges();
            selection.addRange(range);
            """)
        try await Task.sleep(for: .milliseconds(100))
    }
}

func waitUntil(
    timeout: Duration = .seconds(5),
    sourceLocation: SourceLocation = #_sourceLocation,
    _ condition: () -> Bool
) async throws {
    let deadline = ContinuousClock.now + timeout
    while !condition() {
        guard ContinuousClock.now < deadline else {
            Issue.record("Timed out waiting for condition", sourceLocation: sourceLocation)
            return
        }
        try await Task.sleep(for: .milliseconds(20))
    }
}
