import SwiftUI
import ZSSRichTextEditor

private let sampleHTML = """
<!-- This is an HTML comment -->
<h1>ZSSRichTextEditor</h1>
<p>This is a test of the <strong>ZSSRichTextEditor</strong> by <a title="Zed Said" href="https://www.zedsaid.com">Zed Said Studio</a>.</p>
<ul><li>Select text and use the toolbar</li><li>Tap <b>&lt;/&gt;</b> to edit the HTML source</li></ul>
"""

/// Every toolbar item, plus a button that shows the current HTML.
struct FullEditorDemo: View {
    @State private var editor = RichTextEditorController(html: sampleHTML, baseURL: URL(string: "https://www.zedsaid.com"))
    @State private var exportedHTML: String?

    var body: some View {
        RichTextEditor(editor)
            .richTextToolbarVisibility(.always)
            .navigationTitle("Full Editor")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                Button("Export", systemImage: "square.and.arrow.up") {
                    Task { exportedHTML = try? await editor.currentHTML(formatted: true) }
                }
            }
            .sheet(item: $exportedHTML) { html in
                NavigationStack {
                    ScrollView {
                        Text(html)
                            .font(.callout.monospaced())
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding()
                    }
                    .navigationTitle("HTML")
                    .navigationBarTitleDisplayMode(.inline)
                }
            }
    }
}

/// Only a few toolbar items, in a chosen order.
struct SelectiveToolbarDemo: View {
    @State private var editor = RichTextEditorController(html: "<p>Only bold, italic, lists and links are available here.</p>")

    var body: some View {
        RichTextEditor(editor)
            .richTextToolbar([.bold, .italic, .unorderedList, .orderedList, .link])
            .navigationTitle("Selective Toolbar")
    }
}

/// Your own buttons at the end of the toolbar.
struct CustomButtonsDemo: View {
    @State private var editor = RichTextEditorController(html: "<p>Use the buttons at the end of the toolbar.</p>")

    var body: some View {
        RichTextEditor(editor) {
            Button("Insert Date", systemImage: "calendar") {
                editor.insertHTML("<time>\(Date.now.formatted(date: .abbreviated, time: .omitted))</time>")
            }
            Button("Insert Signature", systemImage: "signature") {
                editor.insertHTML("<p>— <em>Sent from ZSSRichTextEditor</em></p>")
            }
        }
        .richTextToolbar(.compact)
        .navigationTitle("Custom Buttons")
    }
}

/// Custom CSS for the content and a tint for the toolbar.
struct StylingDemo: View {
    @State private var editor = RichTextEditorController(
        html: "<h2>Styled content</h2><p>Links look <a href=\"https://example.com\">like this</a>, and <blockquote>quotes like this.</blockquote></p>",
        customCSS: """
        body { font-family: Georgia, serif; }
        h2 { color: #c2185b; }
        a { color: #c2185b; text-decoration: none; border-bottom: 1px dotted; }
        blockquote { border-left-color: #c2185b; font-style: italic; }
        """
    )

    var body: some View {
        RichTextEditor(editor)
            .tint(.pink)
            .navigationTitle("Custom CSS and Tint")
    }
}

struct PlaceholderDemo: View {
    @State private var editor = RichTextEditorController(placeholder: "This placeholder shows while there is no content.")

    var body: some View {
        RichTextEditor(editor)
            .navigationTitle("Placeholder")
    }
}

/// Uses `activeToken` to offer autocomplete while typing `@` or `#`.
struct MentionsDemo: View {
    @State private var editor = RichTextEditorController(placeholder: "Type @ or # to see suggestions…")

    private let people = ["nic", "nina", "douglas", "zed"]
    private let tags = ["swift", "swiftui", "ios", "html"]

    private var suggestions: [String] {
        guard let token = editor.activeToken else { return [] }
        let pool = token.kind == .mention ? people : tags
        return pool.filter { $0.hasPrefix(token.word.lowercased()) && $0 != token.word.lowercased() }
    }

    var body: some View {
        RichTextEditor(editor)
            .safeAreaInset(edge: .top) {
                if let token = editor.activeToken, !suggestions.isEmpty {
                    ScrollView(.horizontal) {
                        HStack {
                            ForEach(suggestions, id: \.self) { word in
                                Button(token.kind == .mention ? "@\(word)" : "#\(word)") {
                                    let href = token.kind == .mention ? "/people/\(word)" : "/tags/\(word)"
                                    let prefix = token.kind == .mention ? "@" : "#"
                                    editor.replaceActiveToken(with: "<a href=\"\(href)\">\(prefix)\(word)</a>&nbsp;")
                                }
                                .buttonStyle(.glass)
                            }
                        }
                        .padding(.horizontal)
                    }
                    .scrollIndicators(.hidden)
                }
            }
            .navigationTitle("Hashtags and Mentions")
    }
}

struct LargeDocumentDemo: View {
    @State private var editor = RichTextEditorController(
        html: (1...200).map { "<h3>Section \($0)</h3><p>Lorem ipsum dolor sit amet, consectetur adipiscing elit. Integer posuere erat a ante venenatis dapibus.</p>" }.joined()
    )

    var body: some View {
        RichTextEditor(editor)
            .navigationTitle("Large Document")
            .toolbar {
                Text("\(editor.text.split(whereSeparator: \.isWhitespace).count) words")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
    }
}

extension String: @retroactive Identifiable {
    public var id: String { self }
}
