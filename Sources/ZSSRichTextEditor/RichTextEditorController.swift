import Foundation
import Observation
import OSLog
import WebKit

/// Owns an editor's web page and is the API for reading and changing its content.
///
/// Create one per editor, keep it in `@State`, and pass it to ``RichTextEditor``:
///
/// ```swift
/// @State private var editor = RichTextEditorController(html: "<p>Hello</p>")
///
/// var body: some View {
///     RichTextEditor(editor)
///         .onChange(of: editor.html) { _, html in save(html) }
/// }
/// ```
///
/// Commands may be issued immediately, before the page has loaded: they are queued
/// and run in order once it is ready.
@Observable
public final class RichTextEditorController {
    /// The editor's HTML. Updated shortly after each change; use ``currentHTML(formatted:)`` when you need it exactly.
    public private(set) var html: String
    /// The editor's content as plain text.
    public private(set) var text = ""
    /// Formatting at the current selection.
    public private(set) var formatting = FormattingState()
    /// Whether the editable area has keyboard focus.
    public private(set) var isFocused = false
    /// Whether the editor page has finished loading.
    public private(set) var isReady = false
    /// The `#hashtag` or `@mention` being typed at the caret, if any.
    public private(set) var activeToken: RichTextToken?

    /// Text shown while the editor is empty.
    public var placeholder: String {
        didSet { enqueue("zss.setPlaceholder(text)", ["text": placeholder]) }
    }

    /// Extra CSS applied to the edited content, e.g. `"a { color: red; }"`.
    public var customCSS: String {
        didSet { enqueue("zss.setCustomCSS(css)", ["css": customCSS]) }
    }

    /// Whether the HTML source view pretty-prints block elements onto separate lines.
    public var formatsHTMLSource = true

    /// The URL relative links and images resolve against.
    public let baseURL: URL?

    @ObservationIgnored let page: WebPage
    /// Bumped by every `setHTML`, so content messages from before it are ignored.
    @ObservationIgnored private var contentGeneration = 0
    @ObservationIgnored private let scripts: AsyncStream<Script>.Continuation
    @ObservationIgnored private let logger = Logger(subsystem: "com.zedsaid.ZSSRichTextEditor", category: "Editor")

    /// - Parameters:
    ///   - html: The initial content.
    ///   - baseURL: The URL relative links and images resolve against.
    ///   - placeholder: Text shown while the editor is empty.
    ///   - customCSS: Extra CSS applied to the edited content.
    public init(html: String = "", baseURL: URL? = nil, placeholder: String = "", customCSS: String = "") {
        self.html = html
        self.baseURL = baseURL
        self.placeholder = placeholder
        self.customCSS = customCSS

        let messageHandler = ScriptMessageHandler()
        let navigationGate = NavigationGate()
        page = WebPage(
            configuration: Self.makeConfiguration(messageHandler: messageHandler),
            navigationDecider: EditorNavigationDecider(gate: navigationGate)
        )

        let (stream, continuation) = AsyncStream.makeStream(of: Script.self)
        scripts = continuation
        messageHandler.controller = self

        let loader = PageLoader(page: page, gate: navigationGate, baseURL: baseURL)
        Task { [weak self] in
            await Self.runScripts(from: stream, loader: loader) { self?.restorableState }
        }
    }

    /// Loads the page, then runs every queued script in order for as long as the controller exists.
    /// If loading fails, or the page dies later (WebKit kills web content processes, especially in the
    /// background), it reloads and restores the content before running the next script.
    private static func runScripts(
        from stream: AsyncStream<Script>,
        loader: PageLoader,
        state: @escaping @MainActor () -> RestorableState?
    ) async {
        let logger = Logger(subsystem: "com.zedsaid.ZSSRichTextEditor", category: "Editor")
        var isLoaded = false

        func load() async {
            guard let state = state() else { return }
            state.setReady(false)
            isLoaded = await loader.load(restoring: state)
            state.setReady(isLoaded)
        }

        await load()
        for await script in stream {
            switch script.action {
            case .run:
                break
            case .reload:
                await load()
                script.completion?(isLoaded ? .success(nil) : .failure(EditorError.pageUnavailable))
                continue
            case .reloadIfNeeded:
                let isAlive = isLoaded ? await loader.isAlive() : false
                if !isAlive {
                    logger.notice("Editor page was lost; reloading")
                    await load()
                }
                script.completion?(isLoaded ? .success(nil) : .failure(EditorError.pageUnavailable))
                continue
            }
            if !isLoaded { await load() }
            guard isLoaded else {
                script.completion?(.failure(EditorError.pageUnavailable))
                continue
            }
            do {
                // Run first: `completion?(...)` would skip evaluating its argument when there's no completion.
                let result = try await loader.run(script)
                script.completion?(.success(result))
            } catch {
                if await loader.isAlive() {
                    logger.error("Editor script failed: \(script.body, privacy: .public): \(String(describing: error), privacy: .public)")
                    script.completion?(.failure(error))
                    continue
                }
                logger.error("Editor page was lost; reloading")
                await load()
                do {
                    guard isLoaded else { throw EditorError.pageUnavailable }
                    let result = try await loader.run(script)
                    script.completion?(.success(result))
                } catch {
                    script.completion?(.failure(error))
                }
            }
        }
    }

    /// What's needed to rebuild the page after a reload.
    private var restorableState: RestorableState {
        RestorableState(
            html: html, generation: contentGeneration, placeholder: placeholder, customCSS: customCSS,
            setReady: { [weak self] in self?.isReady = $0 }
        )
    }

    deinit {
        scripts.finish()
    }

    // MARK: - Content

    /// Replaces the editor's content. This starts a new document, so undo history is cleared.
    public func setHTML(_ html: String) {
        contentGeneration += 1
        self.html = html
        // WebKit only clears undo history on navigation, and undoing edits from the previous
        // document against the new one corrupts it. So reload the page with the new content.
        scripts.yield(Script(action: .reload))
    }

    /// Reloads the editor if WebKit has terminated its web content process, restoring the content.
    ///
    /// iOS may kill the process while the app is in the background, leaving a blank page.
    /// ``RichTextEditor`` calls this when it appears and when the app becomes active; call it
    /// yourself if you show the page another way.
    public func reloadIfNeeded() {
        scripts.yield(Script(action: .reloadIfNeeded))
    }

    /// Sends any pending content change to ``html`` right away instead of after the typing pause.
    public func flushChanges() {
        enqueue("zss.flushContent()")
    }

    /// Inserts HTML at the caret, replacing any selection.
    public func insertHTML(_ html: String) {
        enqueue("zss.insertHTML(html)", ["html": html])
    }

    /// Reads the editor's HTML after every queued command has run.
    /// - Parameter formatted: Put each block-level element on its own indented line.
    public func currentHTML(formatted: Bool = false) async throws -> String {
        try await evaluate("return zss.getHTML(pretty)", ["pretty": formatted]) as? String ?? ""
    }

    /// Reads the editor's plain text after every queued command has run.
    public func currentText() async throws -> String {
        try await evaluate("return zss.getText()") as? String ?? ""
    }

    // MARK: - Formatting

    /// Applies a formatting command at the current selection.
    public func perform(_ command: RichTextCommand) {
        let script = command.script
        enqueue(script.body, script.arguments)
    }

    /// Links the selection, inserts a new link at the caret, or updates the link the caret is in.
    /// - Returns: `false` if `url` is not an allowed link (see ``LinkNormalizer``); nothing is changed.
    @discardableResult
    public func setLink(url: String, title: String = "") -> Bool {
        guard let href = linkTarget(for: url) else { return false }
        enqueue("zss.setLink(href, title)", ["href": href, "title": title])
        return true
    }

    /// Keeps an existing link's target exactly as it is when it wasn't changed, so editing only
    /// the title of a relative link like `page.html` doesn't turn it into `https://page.html`.
    private func linkTarget(for url: String) -> String? {
        let trimmed = url.trimmingCharacters(in: .whitespacesAndNewlines)
        if let existing = formatting.link?.href, !existing.isEmpty, trimmed == existing,
           LinkNormalizer.scheme(of: existing).map(LinkNormalizer.allowedSchemes.contains) ?? true,
           LinkNormalizer.isFreeOfAmbiguousCharacters(existing) {
            return existing
        }
        return LinkNormalizer.normalize(url)
    }

    /// Turns the selected text into a link to itself, like `example.com` → `https://example.com`.
    @discardableResult
    public func quickLink() -> Bool {
        setLink(url: formatting.selectedText)
    }

    /// Inserts an image at the caret, or updates the image the user selected.
    /// - Parameter source: A URL (absolute or relative to ``baseURL``) or a `data:` URI.
    public func setImage(source: String, alt: String = "") {
        enqueue("zss.setImage(src, alt)", ["src": source, "alt": alt])
    }

    /// Replaces the ``activeToken`` being typed with the given HTML, e.g. a completed mention.
    ///
    /// End the HTML with a space (`&nbsp;`) so the caret leaves the token; otherwise the
    /// completed word is detected as the active token again.
    public func replaceActiveToken(with html: String) {
        guard activeToken != nil else { return }
        activeToken = nil
        // The editor re-reads the token at the caret, so typing since the last update isn't lost.
        enqueue("zss.replaceTokenBeforeCaret(html)", ["html": html])
    }

    // MARK: - Focus

    /// Focuses the editor. iOS shows the keyboard only when this follows a user interaction.
    public func focus(atEnd: Bool = false) {
        enqueue("zss.focus(atEnd)", ["atEnd": atEnd])
    }

    public func blur() {
        enqueue("zss.blur()")
    }

    // MARK: - Bridge

    func handle(_ message: EditorMessage) {
        switch message {
        case let .content(html, text, token, generation, isFromSetHTML):
            // Ignore content posted before the latest setHTML (e.g. a pending typing update).
            guard generation == contentGeneration else { return }
            // After setHTML, keep the HTML exactly as given rather than WebKit's normalized copy,
            // so onChange(of: html) doesn't fire without an edit.
            if !isFromSetHTML, self.html != html { self.html = html }
            if self.text != text { self.text = text }
            let newToken = RichTextToken(precedingCaret: token)
            if activeToken != newToken { activeToken = newToken }
        case .state(let state):
            if formatting != state { formatting = state }
        case .focus(let focused):
            isFocused = focused
        }
    }

    private func enqueue(
        _ body: String,
        _ arguments: [String: any Sendable] = [:],
        completion: (@MainActor (Result<Any?, any Error>) -> Void)? = nil
    ) {
        scripts.yield(Script(body: body, arguments: arguments, completion: completion))
    }

    private func evaluate(_ body: String, _ arguments: [String: any Sendable] = [:]) async throws -> Any? {
        try await withCheckedThrowingContinuation { continuation in
            enqueue(body, arguments) { result in
                switch result {
                case .success(let value): continuation.resume(returning: UncheckedBox(value))
                case .failure(let error): continuation.resume(throwing: error)
                }
            }
        }.value
    }

    private static func makeConfiguration(messageHandler: ScriptMessageHandler) -> WebPage.Configuration {
        let world = EditorTemplate.contentWorld
        let contentController = WKUserContentController()
        contentController.add(messageHandler, contentWorld: world, name: "zss")
        if let script = try? EditorTemplate.script() {
            contentController.addUserScript(
                WKUserScript(source: script, injectionTime: .atDocumentEnd, forMainFrameOnly: true, in: world)
            )
        }
        var configuration = WebPage.Configuration()
        configuration.userContentController = contentController
        configuration.dataDetectorTypes = []
        configuration.allowsInlinePredictions = true
        return configuration
    }
}

// MARK: - Supporting types

public enum EditorError: Error {
    /// The editor page could not be loaded.
    case pageUnavailable
}

private struct RestorableState {
    var html: String
    var generation: Int
    var placeholder: String
    var customCSS: String
    var setReady: @MainActor (Bool) -> Void
}

/// Loads the editor template into the page and runs scripts in the editor's content world.
private struct PageLoader {
    let page: WebPage
    let gate: NavigationGate
    let baseURL: URL?

    func load(restoring state: RestorableState) async -> Bool {
        let logger = Logger(subsystem: "com.zedsaid.ZSSRichTextEditor", category: "Editor")
        do {
            gate.isOpen = true
            defer { gate.isOpen = false }
            for try await _ in page.load(html: try EditorTemplate.html(), baseURL: baseURL ?? EditorTemplate.blankURL) {}
            _ = try await page.callJavaScript(
                "zss.setPlaceholder(placeholder); zss.setCustomCSS(css); zss.setHTML(html, generation);",
                arguments: [
                    "placeholder": state.placeholder, "css": state.customCSS,
                    "html": state.html, "generation": state.generation,
                ],
                contentWorld: EditorTemplate.contentWorld
            )
            return true
        } catch {
            logger.error("Editor page failed to load: \(String(describing: error), privacy: .public)")
            return false
        }
    }

    func run(_ script: Script) async throws -> Any? {
        try await page.callJavaScript(script.body, arguments: script.arguments, contentWorld: EditorTemplate.contentWorld)
    }

    /// Whether the editor script is still running in the page.
    func isAlive() async -> Bool {
        let type = try? await page.callJavaScript("return typeof zss", contentWorld: EditorTemplate.contentWorld)
        return type as? String == "object"
    }
}

private struct Script {
    enum Action {
        /// Run `body` in the editor.
        case run
        /// Reload the editor page from the controller's current state.
        case reload
        /// Reload only if the page has been lost.
        case reloadIfNeeded
    }

    var action: Action = .run
    var body = ""
    var arguments: [String: any Sendable] = [:]
    var completion: (@MainActor (Result<Any?, any Error>) -> Void)?
}

/// Carries a JavaScript result (Foundation objects) back across the continuation.
private struct UncheckedBox: @unchecked Sendable {
    let value: Any?
    init(_ value: Any?) { self.value = value }
}

/// Receives messages from `editor.js`. Held weakly to avoid a cycle through WebKit.
private final class ScriptMessageHandler: NSObject, WKScriptMessageHandler {
    weak var controller: RichTextEditorController?

    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        do {
            controller?.handle(try EditorMessage(body: message.body))
        } catch {
            Logger(subsystem: "com.zedsaid.ZSSRichTextEditor", category: "Bridge")
                .error("Ignoring malformed editor message: \(String(describing: error), privacy: .public)")
        }
    }
}

/// Open only while the controller loads the editor template.
private final class NavigationGate {
    var isOpen = false
}

/// Blocks every main-frame navigation except loading the editor itself,
/// so content can never navigate the editor away (links, forms, meta refresh).
/// Subframes (embedded videos and the like) may load normally.
private struct EditorNavigationDecider: WebPage.NavigationDeciding {
    let gate: NavigationGate

    func decidePolicy(
        for action: WebPage.NavigationAction,
        preferences: inout WebPage.NavigationPreferences
    ) async -> WKNavigationActionPolicy {
        guard action.target?.isMainFrame ?? true else { return .allow }
        return gate.isOpen ? .allow : .cancel
    }
}

/// The bundled editor page.
enum EditorTemplate {
    static let contentWorld = WKContentWorld.world(name: "ZSSRichTextEditor")
    static let blankURL = URL(string: "about:blank")!

    enum ResourceError: Error {
        case missing(String)
    }

    static func html() throws -> String {
        try resource("editor", "html").replacing("/*ZSS_BASE_CSS*/", with: try resource("editor", "css"))
    }

    static func script() throws -> String {
        try resource("editor", "js")
    }

    private static func resource(_ name: String, _ ext: String) throws -> String {
        guard let url = Bundle.module.url(forResource: name, withExtension: ext) else {
            throw ResourceError.missing("\(name).\(ext)")
        }
        return try String(contentsOf: url, encoding: .utf8)
    }
}
