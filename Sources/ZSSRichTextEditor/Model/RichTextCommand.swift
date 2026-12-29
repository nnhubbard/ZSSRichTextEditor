import Foundation

/// An editing operation applied at the current selection.
public enum RichTextCommand: Sendable, Equatable {
    case bold, italic, underline, strikethrough
    case `subscript`, superscript
    case removeFormat
    case undo, redo
    case orderedList, unorderedList
    case indent, outdent
    case align(FormattingState.TextAlignment)
    /// Applies a block style. Applying the current heading or quote again turns it back into a paragraph.
    case blockStyle(FormattingState.BlockStyle)
    case horizontalRule
    /// Any CSS color, e.g. `#ff0000`.
    case textColor(String)
    case backgroundColor(String)
    case font(RichTextFont)
    case removeLink

    /// The JavaScript to run and its arguments. Values are passed as real JS arguments, never spliced into source.
    var script: (body: String, arguments: [String: any Sendable]) {
        switch self {
        case .bold: exec("bold")
        case .italic: exec("italic")
        case .underline: exec("underline")
        case .strikethrough: exec("strikeThrough")
        case .subscript: exec("subscript")
        case .superscript: exec("superscript")
        case .removeFormat: exec("removeFormat")
        case .undo: exec("undo")
        case .redo: exec("redo")
        case .orderedList: exec("insertOrderedList")
        case .unorderedList: exec("insertUnorderedList")
        case .indent: exec("indent")
        case .outdent: exec("outdent")
        case .align(.left): exec("justifyLeft")
        case .align(.center): exec("justifyCenter")
        case .align(.right): exec("justifyRight")
        case .align(.justify): exec("justifyFull")
        case .horizontalRule: exec("insertHorizontalRule")
        case .blockStyle(let style):
            ("zss.toggleBlock(tag)", ["tag": style.rawValue])
        case .textColor(let color):
            ("zss.execWithCSS('foreColor', value)", ["value": color])
        case .backgroundColor(let color):
            ("zss.execWithCSS('hiliteColor', value)", ["value": color])
        case .font(let font):
            ("zss.execWithCSS('fontName', value)", ["value": font.cssFamily])
        case .removeLink:
            ("zss.removeLink()", [:])
        }
    }

    private func exec(_ command: String) -> (body: String, arguments: [String: any Sendable]) {
        ("zss.exec(command)", ["command": command])
    }
}
