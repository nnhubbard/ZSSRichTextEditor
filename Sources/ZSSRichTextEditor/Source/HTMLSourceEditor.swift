import SwiftUI
import UIKit

/// A plain-text editor for HTML with syntax highlighting.
struct HTMLSourceEditor: UIViewRepresentable {
    @Binding var text: String

    func makeUIView(context: Context) -> UITextView {
        let textView = UITextView()
        textView.backgroundColor = .systemBackground
        textView.font = Self.font
        textView.adjustsFontForContentSizeCategory = true
        textView.autocapitalizationType = .none
        textView.autocorrectionType = .no
        textView.spellCheckingType = .no
        textView.smartQuotesType = .no
        textView.smartDashesType = .no
        textView.smartInsertDeleteType = .no
        textView.keyboardDismissMode = .interactive
        textView.alwaysBounceVertical = true
        textView.textContainerInset = UIEdgeInsets(top: 12, left: 8, bottom: 12, right: 8)
        textView.accessibilityLabel = String(localized: "HTML Source", bundle: .module)
        textView.delegate = context.coordinator
        textView.textStorage.delegate = context.coordinator
        textView.text = text
        return textView
    }

    func updateUIView(_ textView: UITextView, context: Context) {
        context.coordinator.text = $text
        if textView.text != text {
            textView.text = text
        }
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(text: $text)
    }

    static var font: UIFont {
        UIFontMetrics(forTextStyle: .body).scaledFont(for: .monospacedSystemFont(ofSize: 15, weight: .regular))
    }

    final class Coordinator: NSObject, UITextViewDelegate, NSTextStorageDelegate {
        var text: Binding<String>

        init(text: Binding<String>) {
            self.text = text
        }

        func textViewDidChange(_ textView: UITextView) {
            text.wrappedValue = textView.text
        }

        func textStorage(
            _ textStorage: NSTextStorage,
            didProcessEditing editedMask: NSTextStorage.EditActions,
            range editedRange: NSRange,
            changeInLength delta: Int
        ) {
            guard editedMask.contains(.editedCharacters) else { return }
            let whole = NSRange(location: 0, length: textStorage.length)
            textStorage.setAttributes([.font: HTMLSourceEditor.font, .foregroundColor: UIColor.label], range: whole)
            for token in HTMLSyntaxHighlighter.tokens(in: textStorage.string) {
                textStorage.addAttribute(.foregroundColor, value: Self.color(for: token.kind), range: token.range)
            }
        }

        private static func color(for kind: HTMLSyntaxHighlighter.Kind) -> UIColor {
            switch kind {
            case .tag: .systemPink
            case .attributeName: .systemOrange
            case .attributeValue: .systemBlue
            case .comment: .secondaryLabel
            case .entity: .systemTeal
            case .doctype: .systemPurple
            }
        }
    }
}
