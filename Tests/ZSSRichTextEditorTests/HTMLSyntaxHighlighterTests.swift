import Foundation
import Testing
@testable import ZSSRichTextEditor

@Suite("HTMLSyntaxHighlighter")
struct HTMLSyntaxHighlighterTests {
    /// Each token as (kind, text) for readable assertions.
    private func highlight(_ html: String) -> [(HTMLSyntaxHighlighter.Kind, String)] {
        HTMLSyntaxHighlighter.tokens(in: html).map { ($0.kind, (html as NSString).substring(with: $0.range)) }
    }

    @Test func tagsAttributesAndValues() {
        let tokens = highlight(#"<a href="x.html" title='t' data-x=1 hidden>link</a>"#)
        #expect(tokens.map(\.0) == [
            .tag, .attributeName, .attributeValue, .attributeName, .attributeValue,
            .attributeName, .attributeValue, .attributeName, .tag, .tag, .tag,
        ])
        #expect(tokens.map(\.1) == [
            "<a", "href", #""x.html""#, "title", "'t'", "data-x", "1", "hidden", ">", "</a", ">",
        ])
    }

    @Test func selfClosingTag() {
        #expect(highlight(#"<img src="a.png" />"#).map(\.1) == ["<img", "src", #""a.png""#, "/>"])
    }

    @Test func commentsAndDoctypeAreSingleTokens() {
        let tokens = highlight("<!DOCTYPE html><!-- <b>not a tag</b> -->")
        #expect(tokens.map(\.0) == [.doctype, .comment])
    }

    @Test func entitiesOutsideTags() {
        let tokens = highlight("a &amp; b &#169; &#x1F600; &notanentity")
        #expect(tokens.map(\.1) == ["&amp;", "&#169;", "&#x1F600;"])
        #expect(tokens.allSatisfy { $0.0 == .entity })
    }

    @Test func textWithoutMarkupHasNoTokens() {
        #expect(highlight("just text, 1 < 2 and 3 > 2").isEmpty)
    }

    @Test func unterminatedInputDoesNotCrash() {
        #expect(!highlight(#"<p class="open"#).isEmpty)
        #expect(highlight("<!-- open").map(\.0) == [.comment])
    }

    @Test func rangesAreUTF16() {
        let html = "👩🏽‍💻<b>x</b>"
        let first = HTMLSyntaxHighlighter.tokens(in: html)[0]
        #expect(first.range.location == ("👩🏽‍💻" as NSString).length)
    }
}
