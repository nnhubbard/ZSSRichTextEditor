import SwiftUI

/// Toolbar actions that need UI owned by ``RichTextEditor``.
enum ToolbarRequest {
    case link, image, textColor, backgroundColor, toggleSource
}

struct EditorToolbar<Accessory: View>: View {
    let controller: RichTextEditorController
    let items: [RichTextToolbarItem]
    let isShowingSource: Bool
    let accessory: Accessory
    let request: (ToolbarRequest) -> Void

    @Environment(\.richTextFonts) private var fonts

    var body: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 2) {
                ForEach(items) { item in
                    control(for: item)
                        .disabled(isShowingSource && item != .source)
                }
                accessory
                    .disabled(isShowingSource)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
        }
        .scrollIndicators(.hidden)
        .labelStyle(.iconOnly)
        // Keep menus monochrome like the other buttons instead of drawing them in the tint color.
        .menuStyle(.button)
        .buttonStyle(.plain)
        .glassEffect(.regular.interactive(), in: .capsule)
        .padding(.horizontal, 8)
        .padding(.bottom, 4)
    }

    private var formatting: FormattingState { controller.formatting }

    @ViewBuilder
    private func control(for item: RichTextToolbarItem) -> some View {
        switch item {
        case .bold: toggle(item, formatting.isBold, .bold)
        case .italic: toggle(item, formatting.isItalic, .italic)
        case .underline: toggle(item, formatting.isUnderlined, .underline)
        case .strikethrough: toggle(item, formatting.isStrikethrough, .strikethrough)
        case .subscript: toggle(item, formatting.isSubscript, .subscript)
        case .superscript: toggle(item, formatting.isSuperscript, .superscript)
        case .orderedList: toggle(item, formatting.isOrderedList, .orderedList)
        case .unorderedList: toggle(item, formatting.isUnorderedList, .unorderedList)
        case .removeFormat: command(item, .removeFormat)
        case .indent: command(item, .indent)
        case .outdent: command(item, .outdent)
        case .horizontalRule: command(item, .horizontalRule)
        case .undo: command(item, .undo).disabled(!formatting.canUndo)
        case .redo: command(item, .redo).disabled(!formatting.canRedo)
        case .quickLink:
            ToolbarButton(item: item) { controller.quickLink() }
                .disabled(formatting.selectedText.isEmpty)
        case .link: ToolbarButton(item: item, isOn: formatting.link != nil) { request(.link) }
        case .image: ToolbarButton(item: item, isOn: formatting.image != nil) { request(.image) }
        case .textColor: ToolbarButton(item: item) { request(.textColor) }
        case .backgroundColor: ToolbarButton(item: item, isOn: !formatting.backgroundColor.isEmpty) { request(.backgroundColor) }
        case .source: ToolbarButton(item: item, isOn: isShowingSource) { request(.toggleSource) }
        case .font: fontMenu(item)
        case .blockStyle: blockStyleMenu(item)
        case .alignment: alignmentMenu(item)
        }
    }

    private func toggle(_ item: RichTextToolbarItem, _ isOn: Bool, _ command: RichTextCommand) -> some View {
        ToolbarButton(item: item, isOn: isOn) { controller.perform(command) }
    }

    private func command(_ item: RichTextToolbarItem, _ command: RichTextCommand) -> some View {
        ToolbarButton(item: item) { controller.perform(command) }
    }

    private func fontMenu(_ item: RichTextToolbarItem) -> some View {
        Menu {
            ForEach(fonts) { font in
                Button {
                    controller.perform(.font(font))
                } label: {
                    Text(font.name)
                    if formatting.fontFamily.localizedCaseInsensitiveContains(font.name) {
                        Image(systemName: "checkmark")
                    }
                }
            }
        } label: {
            ToolbarIcon(item: item)
        }
    }

    private func blockStyleMenu(_ item: RichTextToolbarItem) -> some View {
        Menu {
            Picker(item.title, selection: Binding(
                get: { formatting.blockStyle },
                set: { style in style.map { controller.perform(.blockStyle($0)) } }
            )) {
                ForEach(FormattingState.BlockStyle.allCases) { style in
                    Text(style.title).tag(Optional(style))
                }
            }
        } label: {
            ToolbarIcon(item: item, isOn: formatting.blockStyle.map { $0 != .paragraph } ?? false)
        }
    }

    private func alignmentMenu(_ item: RichTextToolbarItem) -> some View {
        Menu {
            Picker(item.title, selection: Binding(
                get: { formatting.alignment },
                set: { controller.perform(.align($0)) }
            )) {
                ForEach(FormattingState.TextAlignment.allCases, id: \.self) { alignment in
                    Label(alignment.title, systemImage: alignment.systemImage).tag(alignment)
                }
            }
        } label: {
            Label(item.title, systemImage: formatting.alignment.systemImage)
                .font(.body.weight(.medium))
                .foregroundStyle(.primary)
                .frame(minWidth: 36, minHeight: 36)
                .contentShape(.rect)
        }
    }
}

private struct ToolbarButton: View {
    let item: RichTextToolbarItem
    var isOn = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            ToolbarIcon(item: item, isOn: isOn)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}

private struct ToolbarIcon: View {
    let item: RichTextToolbarItem
    var isOn = false

    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        Label(item.title, systemImage: item.systemImage)
            .font(.body.weight(.medium))
            .foregroundStyle(isOn ? AnyShapeStyle(.tint) : AnyShapeStyle(isEnabled ? .primary : .tertiary))
            .frame(minWidth: 36, minHeight: 36)
            .background {
                if isOn {
                    Capsule().fill(.tint.opacity(0.15))
                }
            }
            .contentShape(.rect)
    }
}
