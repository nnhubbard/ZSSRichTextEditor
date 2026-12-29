import SwiftUI
import WebKit

/// A WYSIWYG HTML editor with a formatting toolbar and an HTML source view.
///
/// ```swift
/// @State private var editor = RichTextEditorController(html: "<p>Hello</p>", placeholder: "Write something…")
///
/// var body: some View {
///     RichTextEditor(editor)
///         .richTextToolbar(.compact)
///         .onChange(of: editor.html) { _, html in draft.body = html }
/// }
/// ```
///
/// Add your own toolbar buttons with the trailing closure:
///
/// ```swift
/// RichTextEditor(editor) {
///     Button("Signature", systemImage: "signature") { editor.insertHTML(signature) }
/// }
/// ```
public struct RichTextEditor<Accessory: View>: View {
    private let controller: RichTextEditorController
    private let accessory: Accessory

    @Environment(\.richTextToolbarItems) private var toolbarItems
    @Environment(\.richTextToolbarVisibility) private var toolbarVisibility
    @Environment(\.scenePhase) private var scenePhase
    @State private var isShowingSource = false
    @State private var sourceHTML = ""
    /// The source text as last loaded or committed; edits differ from it.
    @State private var sourceBaseline = ""
    /// `controller.html` as last seen by the source view, to tell outside changes from our own.
    @State private var sourceHostHTML = ""
    @State private var sheet: EditorSheet?

    /// - Parameters:
    ///   - controller: The editor's content and commands.
    ///   - accessory: Extra controls shown at the end of the toolbar.
    public init(_ controller: RichTextEditorController, @ViewBuilder accessory: () -> Accessory) {
        self.controller = controller
        self.accessory = accessory()
    }

    public var body: some View {
        WebView(controller.page)
            .webViewContentBackground(.hidden)
            .webViewLinkPreviews(.disabled)
            .webViewBackForwardNavigationGestures(.disabled)
            .webViewMagnificationGestures(.disabled)
            .accessibilityLabel(Text("Rich Text Editor", bundle: .module))
            .overlay {
                if isShowingSource {
                    HTMLSourceEditor(text: $sourceHTML)
                }
            }
            .safeAreaInset(edge: .bottom, spacing: 0) {
                if showsToolbar {
                    EditorToolbar(
                        controller: controller,
                        items: toolbarItems,
                        isShowingSource: isShowingSource,
                        accessory: accessory,
                        request: handle
                    )
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
            .animation(.smooth(duration: 0.2), value: showsToolbar)
            .sheet(item: $sheet, content: sheetContent)
            // Push source edits to the controller after a pause, so `html` and `currentHTML()`
            // stay current and nothing is lost if the view goes away in source mode.
            .task(id: sourceHTML) {
                guard isShowingSource, sourceHTML != sourceBaseline else { return }
                try? await Task.sleep(for: .milliseconds(400))
                guard !Task.isCancelled else { return }
                commitSource()
            }
            .onChange(of: controller.html) { _, html in
                // The host replaced the content while the source view was showing: show the new content
                // instead of overwriting it with stale source on the next edit.
                if isShowingSource, html != sourceHostHTML {
                    sourceHTML = html
                    sourceBaseline = html
                    sourceHostHTML = html
                }
            }
            .onAppear {
                // iOS may have killed the web content process while this was off screen.
                controller.reloadIfNeeded()
            }
            .onChange(of: scenePhase) { _, phase in
                switch phase {
                case .active: controller.reloadIfNeeded()
                case .background: controller.flushChanges()
                default: break
                }
            }
            .onDisappear {
                if isShowingSource { commitSource() }
                // Don't lose the last keystrokes to the typing pause when the user leaves.
                controller.flushChanges()
            }
    }

    private func commitSource() {
        guard sourceHTML != sourceBaseline else { return }
        sourceBaseline = sourceHTML
        sourceHostHTML = sourceHTML
        controller.setHTML(sourceHTML)
    }

    private var showsToolbar: Bool {
        switch toolbarVisibility {
        case .always: true
        case .hidden: false
        case .automatic: controller.isFocused || isShowingSource || sheet != nil
        }
    }

    private func handle(_ request: ToolbarRequest) {
        switch request {
        case .link: sheet = .link
        case .image: sheet = .image
        case .textColor: sheet = .textColor
        case .backgroundColor: sheet = .backgroundColor
        case .toggleSource: Task { await toggleSource() }
        }
    }

    private func toggleSource() async {
        if isShowingSource {
            // Only replace the document if the source was edited; pretty-printing alone must not change it.
            commitSource()
            isShowingSource = false
        } else {
            sourceHTML = (try? await controller.currentHTML(formatted: controller.formatsHTMLSource)) ?? controller.html
            sourceBaseline = sourceHTML
            sourceHostHTML = controller.html
            controller.blur()
            isShowingSource = true
        }
    }

    @ViewBuilder
    private func sheetContent(_ sheet: EditorSheet) -> some View {
        switch sheet {
        case .link:
            LinkEditorSheet(controller: controller)
                .presentationDetents([.medium])
        case .image:
            ImageEditorSheet(controller: controller)
                .presentationDetents([.medium, .large])
        case .textColor:
            ColorPickerSheet(
                title: RichTextToolbarItem.textColor.title,
                initialColor: CSSColor.color(from: controller.formatting.textColor) ?? .label
            ) { color in
                controller.perform(.textColor(CSSColor.string(from: color)))
            }
            .presentationDetents([.medium, .large])
        case .backgroundColor:
            ColorPickerSheet(
                title: RichTextToolbarItem.backgroundColor.title,
                initialColor: CSSColor.color(from: controller.formatting.backgroundColor) ?? .systemYellow
            ) { color in
                controller.perform(.backgroundColor(CSSColor.string(from: color)))
            }
            .presentationDetents([.medium, .large])
        }
    }
}

public extension RichTextEditor where Accessory == EmptyView {
    /// - Parameter controller: The editor's content and commands.
    init(_ controller: RichTextEditorController) {
        self.init(controller) { EmptyView() }
    }
}

private enum EditorSheet: String, Identifiable {
    case link, image, textColor, backgroundColor
    var id: String { rawValue }
}

#Preview("Editor") {
    @Previewable @State var editor = RichTextEditorController(
        html: "<h1>ZSSRichTextEditor</h1><p>This is <b>bold</b>, <i>italic</i> and <a href=\"https://example.com\">linked</a>.</p>",
        placeholder: "Start writing…"
    )
    NavigationStack {
        RichTextEditor(editor)
            .richTextToolbarVisibility(.always)
            .navigationTitle("Editor")
    }
}
