ZSSRichTextEditor
=================

`ZSSRichTextEditor` is a beautiful rich text WYSIWYG editor for iOS and iPadOS, written in Swift and SwiftUI. It includes all of the standard editor tools you would expect, plus an HTML source view with syntax highlighting. It reads and writes HTML.

<p align="center">
  <img src="docs/images/editor-light.png" width="300" alt="The editor in light mode, with a heading, formatted text, a link, a bulleted list and the glass toolbar">
  <img src="docs/images/editor-dark.png" width="300" alt="The same editor in dark mode">
</p>

Requirements
------------

- iOS / iPadOS 26 or later
- Xcode 26 or later, Swift 6.2

Installation
------------

Add the package with Swift Package Manager. In Xcode choose **File › Add Package Dependencies…** and enter the repository URL, or add it to `Package.swift`:

```swift
dependencies: [
    .package(url: "https://github.com/nnhubbard/ZSSRichTextEditor.git", from: "1.0.0"),
]
```

Usage
-----

Create a `RichTextEditorController`, keep it in `@State`, and show it with `RichTextEditor`:

```swift
import SwiftUI
import ZSSRichTextEditor

struct NoteEditor: View {
    @State private var editor = RichTextEditorController(
        html: "<p>This is a test of the <strong>ZSSRichTextEditor</strong>.</p>",
        baseURL: URL(string: "https://www.zedsaid.com"), // for relative links and images
        placeholder: "Start writing…"
    )

    var body: some View {
        RichTextEditor(editor)
            .onChange(of: editor.html) { _, html in
                print("HTML changed:", html)
            }
    }
}
```

### Reading and writing content

```swift
editor.setHTML("<p>New content</p>")
editor.insertHTML("<strong>I love cats!</strong>")   // at the caret

editor.html                                    // updated shortly after each change, observable
editor.text                                    // plain text, observable
let html = try await editor.currentHTML()      // exact, after all pending commands
let pretty = try await editor.currentHTML(formatted: true)
```

Commands can be issued right away, even before the editor has loaded. They are queued and run in order. `setHTML` starts a new document, so it also clears undo history.

`html` follows typing after a short pause. It is brought up to date immediately when the editor loses focus, disappears or the app goes to the background. To force it, for example before saving from a button that doesn't take focus, call `editor.flushChanges()`, or read `try await editor.currentHTML()`.

### Focus and lifecycle

```swift
editor.focus(atEnd: true)
editor.blur()
editor.isFocused   // observable
editor.isReady     // false while the page is loading
```

iOS shows the keyboard for `focus()` only in response to a user action, such as a button tap.

iOS may terminate WebKit's content process while your app is in the background. `RichTextEditor` reloads the page and restores the content when it reappears and when the app becomes active. You can also call `editor.reloadIfNeeded()` yourself; it does nothing if the page is fine.

### Formatting from code

```swift
editor.perform(.bold)
editor.perform(.blockStyle(.heading2))
editor.perform(.textColor("#c2185b"))
editor.setLink(url: "zedsaid.com", title: "Zed Said")   // normalized to https://zedsaid.com
editor.setImage(source: "https://example.com/cat.jpg", alt: "A cat")
```

`setLink` edits the link at the caret, or links the selected text. It returns `false` if the URL isn't allowed (see [Security](#security)). Editing an existing link or image can be undone.

`editor.formatting` describes the current selection (bold, block style, link, image, colors…) if you build your own controls.

### Toolbar

```swift
RichTextEditor(editor)
    .richTextToolbar([.bold, .italic, .blockStyle, .link])  // choose and order items
    .richTextToolbar(.compact)                             // or a preset
    .richTextToolbarVisibility(.always)                    // show even when not editing
    .richTextFonts([.system, .georgia, RichTextFont(name: "Avenir", cssFamily: "Avenir, sans-serif")])
    .tint(.pink)                                           // selected item color
```

Add your own buttons with the trailing closure:

```swift
RichTextEditor(editor) {
    Button("Signature", systemImage: "signature") {
        editor.insertHTML("<p>— Nic</p>")
    }
}
```

### Images from the photo library

The image sheet lets people pick a photo. By default it is downscaled and embedded as a `data:` URI (JPEG, or PNG if it has transparency). Embedding makes documents large, so for real use upload it instead and insert a URL:

```swift
RichTextEditor(editor)
    .richTextImageUploader { image in
        // image.data is encoded as image.contentType (.jpeg or .png)
        try await MyAPI.upload(image.data, contentType: image.contentType)   // return the image's URL
    }
```

### Custom CSS

```swift
editor.customCSS = "a { text-decoration: none; } blockquote { border-left-color: hotpink; }"
```

The editor follows light and dark mode and Dynamic Type automatically.

### Hashtags and mentions

`activeToken` is the `#hashtag` or `@mention` being typed at the caret, so you can offer suggestions. It is set as soon as `#` or `@` is typed (with an empty `word`), and becomes `nil` when the caret leaves the token:

```swift
.onChange(of: editor.activeToken) { _, token in
    guard let token else { suggestions = []; return }
    // token.word is "" right after the prefix: show everything, then narrow as they type
    suggestions = lookup(token.kind, matching: token.word)
}

// When the user picks one:
editor.replaceActiveToken(with: "<a href=\"/people/nic\">@nic</a>&nbsp;")
```

Supported functions
-------------------

Bold, italic, underline, strikethrough, subscript, superscript, clear formatting, fonts, paragraph and headings 1–6, quote, preformatted, left/center/right/justified alignment, undo, redo, bulleted and numbered lists, indent, outdent, insert/edit/remove link, quick link, insert/edit image, horizontal rule, text color, highlight color and HTML source view.

Security
--------

Content is treated as untrusted:

- Scripts in edited HTML never run. A Content Security Policy blocks `<script>`, inline event handlers and `javascript:` URLs.
- The editor's own script lives in an isolated WebKit content world, so content can't call it or message the app.
- Values are passed to JavaScript as real arguments, never spliced into source code.
- Links are limited to `http`, `https`, `mailto`, `tel`, `sms` and relative URLs. Protocol-relative URLs get `https:`, and URLs containing backslashes or control characters are rejected, since browsers would read them as links to another host.
- Content can't navigate the editor away.

Still sanitize HTML on your server before showing it to other people. The editor protects the person editing, not your other readers.

Example app
-----------

Open `Example/ZSSRichTextEditorExample.xcodeproj` and run it to try the editor with full and selective toolbars, custom buttons, custom CSS, a placeholder, hashtag and mention autocomplete and a large document. To open a demo directly, pass the launch argument `-demo` followed by `full`, `selective`, `customButtons`, `styling`, `placeholder`, `mentions` or `large`.

Development
-----------

```sh
# Build
xcodebuild -scheme ZSSRichTextEditor -destination 'generic/platform=iOS Simulator' build

# Test (needs an iOS 26+ simulator)
xcodebuild test -scheme ZSSRichTextEditor -destination 'platform=iOS Simulator,name=iPhone 17'
```

Migrating from 0.x (Objective-C)
--------------------------------

Version 1.0 is a rewrite. Instead of subclassing a view controller, you own a controller object and place a SwiftUI view.

| 0.x | 1.0 |
| :-- | :-- |
| Subclass `ZSSRichTextEditor` | `RichTextEditor(controller)` |
| `setHTML:` / `getHTML:` | `setHTML(_:)` / `currentHTML()` or `html` |
| `insertHTML:` | `insertHTML(_:)` |
| `insertLink:title:` / `insertImage:alt:` | `setLink(url:title:)` / `setImage(source:alt:)` |
| `enabledToolbarItems` | `.richTextToolbar([...])` |
| `alwaysShowToolbar` | `.richTextToolbarVisibility(.always)` |
| `toolbarItemTintColor` / `SelectedTintColor` | `.tint(_:)` |
| `addCustomToolbarItemWithButton:` | Trailing `accessory` closure |
| `setCSS:` | `customCSS` |
| `setPlaceholder:` | `placeholder` |
| `formatHTML` | `formatsHTMLSource` |
| `receiveEditorDidChangeEvents` + `editorDidChangeWithText:andHTML:` | `.onChange(of: editor.html)` |
| `hashtagRecognizedWithWord:` / `mentionRecognizedWithWord:` | `activeToken` |
| `showInsertImageAlternatePicker` | `.richTextImageUploader { }` |
| Individual H1–H6 and alignment items | `.blockStyle` and `.alignment` menus |
| `ZSSRichTextEditorToolbarUnlink` | "Remove Link" in the link sheet, or `perform(.removeLink)` |

CocoaPods is no longer supported. Use Swift Package Manager.

License
-------

MIT. See [LICENSE.txt](LICENSE.txt).

Contact
-------

Visit us online at [zedsaid.com](https://www.zedsaid.com).
