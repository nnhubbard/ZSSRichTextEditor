import ImageIO
import Testing
import UIKit
import UniformTypeIdentifiers
@testable import ZSSRichTextEditor

/// Regression tests for issues found in code review of the Swift rewrite.
@Suite("Review regressions", .serialized, .timeLimit(.minutes(1)))
struct ReviewRegressionTests {
    // MARK: 1. A killed page recovers without waiting for a command

    @Test func reloadIfNeededRestoresALostPage() async throws {
        let editor = RichTextEditorController(html: "<p>keep me</p>")
        _ = try await editor.currentHTML()
        // Simulate the web content process dying. Nothing else is queued afterwards.
        _ = try await editor.page.callJavaScript("delete window.zss", contentWorld: EditorTemplate.contentWorld)

        editor.reloadIfNeeded()

        // Poll the page directly: queuing anything would trigger the lazy recovery and hide the bug.
        let restored = try await editor.pollPage("return typeof zss === 'object' && zss.getHTML(false) !== '' ? zss.getHTML(false) : null")
        #expect(restored as? String == "<p>keep me</p>")
        try await waitUntil { editor.isReady }
    }

    @Test func reloadIfNeededLeavesAHealthyPageAlone() async throws {
        let editor = RichTextEditorController(html: "<p>a</p>")
        _ = try await editor.currentHTML()
        _ = try await editor.page.callJavaScript("window.marker = 1", contentWorld: EditorTemplate.contentWorld)
        editor.reloadIfNeeded()
        _ = try await editor.currentHTML()
        #expect(try await editor.page.callJavaScript("return window.marker ?? 0", contentWorld: EditorTemplate.contentWorld) as? Int == 1)
    }

    // MARK: 2. Pending keystrokes are sent when the user leaves the editor

    @Test func blurSendsPendingContentImmediately() async throws {
        let editor = RichTextEditorController(html: "<p>Hello wor</p>")
        try await editor.placeCaret(after: "p")
        // Type (which starts the typing pause), then leave the editor right away.
        _ = try await editor.evaluate("""
            const editor = document.getElementById('zss-editor');
            editor.querySelector('p').firstChild.appendData('ld');
            editor.dispatchEvent(new InputEvent('input'));
            editor.blur();
            """)
        // Well inside the 120 ms typing pause: only the flush can have delivered it.
        try await Task.sleep(for: .milliseconds(40))
        #expect(editor.html == "<p>Hello world</p>")
    }

    @Test func flushChangesSendsPendingContent() async throws {
        let editor = RichTextEditorController(html: "<p>a</p>")
        _ = try await editor.evaluate("""
            const editor = document.getElementById('zss-editor');
            editor.querySelector('p').firstChild.appendData('b');
            editor.dispatchEvent(new InputEvent('input'));
            """)
        editor.flushChanges()
        _ = try await editor.currentHTML()
        try await Task.sleep(for: .milliseconds(40))
        #expect(editor.html == "<p>ab</p>")
    }

    // MARK: 3. Editing a link's title keeps a relative target

    @Test func editingOnlyTheTitleKeepsARelativeLink() async throws {
        let editor = RichTextEditorController(html: #"<p><a href="page.html">x</a></p>"#)
        try await editor.placeCaret(after: "a")
        try await waitUntil { editor.formatting.link?.href == "page.html" }
        #expect(editor.setLink(url: "page.html", title: "Title"))
        #expect(try await editor.currentHTML() == #"<p><a href="page.html" title="Title">x</a></p>"#)
    }

    @Test func unchangedButUnsafeLinkIsStillRejected() async throws {
        let editor = RichTextEditorController(html: #"<p><a href="javascript:alert(1)">x</a></p>"#)
        try await editor.placeCaret(after: "a")
        try await waitUntil { editor.formatting.link != nil }
        #expect(!editor.setLink(url: "javascript:alert(1)", title: "T"))
    }

    // MARK: 4. Content without text isn't mistaken for an empty document

    @Test(arguments: [
        #"<svg viewBox="0 0 10 10"><circle r="5"></circle></svg>"#,
        #"<p><input type="checkbox"></p>"#,
        "<canvas></canvas>",
    ])
    func textlessContentIsNotEmpty(html: String) async throws {
        let editor = RichTextEditorController(html: html)
        #expect(try await editor.currentHTML() == html)
        #expect(try await editor.evaluate("return document.getElementById('zss-editor').classList.contains('zss-empty')") as? Bool == false)
    }

    @Test(arguments: ["<br>", "<p><br></p>", "<div><b></b></div>"])
    func emptyShellsAreStillEmpty(html: String) async throws {
        let editor = RichTextEditorController(html: html)
        #expect(try await editor.currentHTML() == "")
    }

    // MARK: 5. A cancelled photo is never inserted

    @Test func cancelledPhotoIsNotInserted() async throws {
        let editor = RichTextEditorController(html: "<p>x</p>")
        try await editor.placeCaret(after: "p")
        let task = Task {
            try await ImageProcessing.insertPhoto(TestImages.opaqueJPEG(), alt: "", into: editor) { _ in
                // An uploader that ignores cancellation, as a real network call might.
                try? await Task.sleep(for: .milliseconds(300))
                return URL(string: "https://example.com/uploaded.jpg")!
            }
        }
        try await Task.sleep(for: .milliseconds(100))
        task.cancel()
        #expect(try await task.value == false)
        #expect(try await editor.currentHTML() == "<p>x</p>")
    }

    @Test func uncancelledPhotoIsInserted() async throws {
        let editor = RichTextEditorController(html: "<p>x</p>")
        try await editor.placeCaret(after: "p")
        let inserted = try await ImageProcessing.insertPhoto(TestImages.opaqueJPEG(), alt: "pic", into: editor) { _ in
            URL(string: "https://example.com/uploaded.jpg")!
        }
        #expect(inserted)
        #expect(try await editor.currentHTML().contains(#"<img src="https://example.com/uploaded.jpg" alt="pic">"#))
    }

    // MARK: 6. Undo never replays edits against different content

    @Test func setHTMLClearsUndoHistory() async throws {
        let editor = RichTextEditorController(html: "<p>a</p>")
        try await editor.placeCaret(after: "p")
        editor.insertHTML("<b>typed</b>")
        try await waitUntil { editor.formatting.canUndo }

        editor.setHTML("<p>new document</p>")
        #expect(try await editor.currentHTML() == "<p>new document</p>")
        #expect(try await editor.evaluate("return document.queryCommandEnabled('undo')") as? Bool == false)
        editor.perform(.undo)
        #expect(try await editor.currentHTML() == "<p>new document</p>")
    }

    @Test func editingALinkCanBeUndone() async throws {
        let original = #"<p><a href="https://a.example" title="A">x</a></p>"#
        let editor = RichTextEditorController(html: original)
        try await editor.placeCaret(after: "a")
        try await waitUntil { editor.formatting.link != nil }
        editor.setLink(url: "https://b.example", title: "B")
        #expect(try await editor.currentHTML() == #"<p><a href="https://b.example" title="B">x</a></p>"#)
        editor.perform(.undo)
        #expect(try await editor.currentHTML() == original)
    }

    @Test func editingAnImageCanBeUndone() async throws {
        let original = #"<p>x<img src="a.png" alt="A"></p>"#
        let editor = RichTextEditorController(html: original)
        try await editor.placeCaret(after: "p")
        _ = try await editor.evaluate("document.querySelector('#zss-editor img').click()")
        try await waitUntil { editor.formatting.image?.src == "a.png" }
        editor.setImage(source: "b.png", alt: "B")
        let edited = try await editor.currentHTML()
        #expect(edited.contains(#"<img src="b.png" alt="B">"#))
        #expect(!edited.contains("a.png"))
        #expect(!edited.contains("zss-selected"))
        editor.perform(.undo)
        #expect(try await editor.currentHTML().contains(#"src="a.png""#))
    }

    // MARK: 7. Transparent images keep their transparency

    @Test func transparentImagesStayPNGWithAlpha() async throws {
        let prepared = try #require(await ImageProcessing.prepare(TestImages.transparentPNG()))
        #expect(prepared.contentType == .png)
        #expect(prepared.dataURI.hasPrefix("data:image/png;base64,"))
        #expect(try TestImages.alphaOfTopLeftPixel(prepared.data) == 0)
    }

    @Test func opaqueImagesBecomeJPEG() async throws {
        let prepared = try #require(await ImageProcessing.prepare(TestImages.opaqueJPEG()))
        #expect(prepared.contentType == .jpeg)
        #expect(prepared.dataURI.hasPrefix("data:image/jpeg;base64,"))
    }

    // MARK: 8. Backslashes and control characters can't sneak in another host

    @Test(arguments: [#"/\evil.com"#, "/\t/evil.com", "/\r/evil.com", #"https://a.example\@evil.com"#, "\\\\evil.com"])
    func ambiguousLinksAreRejected(input: String) {
        #expect(LinkNormalizer.normalize(input) == nil)
    }
}

// MARK: - Helpers

extension RichTextEditorController {
    /// Polls the page directly (bypassing the command queue) until `body` returns a non-nil value.
    func pollPage(_ body: String, timeout: Duration = .seconds(5)) async throws -> Any? {
        let deadline = ContinuousClock.now + timeout
        while ContinuousClock.now < deadline {
            // JavaScript null arrives as NSNull, not nil.
            if let value = try? await page.callJavaScript(body, contentWorld: EditorTemplate.contentWorld),
               !(value is NSNull) {
                return value
            }
            try await Task.sleep(for: .milliseconds(50))
        }
        return nil
    }
}

enum TestImages {
    static func opaqueJPEG() -> Data {
        let format = UIGraphicsImageRendererFormat()
        format.opaque = true
        format.scale = 1
        return UIGraphicsImageRenderer(size: CGSize(width: 40, height: 30), format: format).jpegData(withCompressionQuality: 0.9) { context in
            UIColor.systemBlue.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 40, height: 30))
        }
    }

    static func transparentPNG() -> Data {
        let format = UIGraphicsImageRendererFormat()
        format.opaque = false
        format.scale = 1
        return UIGraphicsImageRenderer(size: CGSize(width: 40, height: 40), format: format).pngData { context in
            UIColor.red.setFill()
            context.fill(CGRect(x: 10, y: 10, width: 20, height: 20))   // corners stay transparent
        }
    }

    static func alphaOfTopLeftPixel(_ data: Data) throws -> UInt8 {
        let source = try #require(CGImageSourceCreateWithData(data as CFData, nil))
        let image = try #require(CGImageSourceCreateImageAtIndex(source, 0, nil))
        var pixel = [UInt8](repeating: 255, count: 4)
        let drawn = pixel.withUnsafeMutableBytes { buffer -> Bool in
            guard let context = CGContext(
                data: buffer.baseAddress, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            ) else { return false }
            context.clear(CGRect(x: 0, y: 0, width: 1, height: 1))
            // Draw so that the image's top-left pixel lands on the 1×1 context.
            context.draw(image, in: CGRect(x: 0, y: 1 - CGFloat(image.height), width: CGFloat(image.width), height: CGFloat(image.height)))
            return true
        }
        try #require(drawn)
        return pixel[3]
    }
}
