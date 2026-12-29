import SwiftUI

/// When the editor toolbar is shown.
public enum RichTextToolbarVisibility: Sendable {
    /// While the editor is being edited.
    case automatic
    /// Always, even when the keyboard is hidden.
    case always
    case hidden
}

/// Uploads an image picked from the photo library and returns the URL to insert.
public typealias RichTextImageUploader = @Sendable (PreparedImage) async throws -> URL

extension EnvironmentValues {
    @Entry var richTextToolbarItems: [RichTextToolbarItem] = RichTextToolbarItem.standard
    @Entry var richTextToolbarVisibility: RichTextToolbarVisibility = .automatic
    @Entry var richTextFonts: [RichTextFont] = RichTextFont.defaults
    @Entry var richTextImageUploader: RichTextImageUploader?
}

public extension View {
    /// Chooses and orders the editor toolbar's controls.
    func richTextToolbar(_ items: [RichTextToolbarItem]) -> some View {
        environment(\.richTextToolbarItems, items)
    }

    /// Sets when the editor toolbar is shown.
    func richTextToolbarVisibility(_ visibility: RichTextToolbarVisibility) -> some View {
        environment(\.richTextToolbarVisibility, visibility)
    }

    /// Sets the fonts offered by the toolbar's font menu.
    func richTextFonts(_ fonts: [RichTextFont]) -> some View {
        environment(\.richTextFonts, fonts)
    }

    /// Uploads images picked from the photo library instead of embedding them as `data:` URIs.
    ///
    /// The closure receives the image already downscaled and encoded (JPEG, or PNG when it has
    /// transparency; see ``PreparedImage/contentType``) and returns the URL to insert.
    func richTextImageUploader(_ uploader: @escaping RichTextImageUploader) -> some View {
        environment(\.richTextImageUploader, uploader)
    }
}
