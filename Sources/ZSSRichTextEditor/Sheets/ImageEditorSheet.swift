import PhotosUI
import SwiftUI

struct ImageEditorSheet: View {
    let controller: RichTextEditorController

    @Environment(\.dismiss) private var dismiss
    @Environment(\.richTextImageUploader) private var uploader
    @State private var source = ""
    @State private var alt = ""
    @State private var photo: PhotosPickerItem?
    @State private var isProcessing = false
    @State private var errorMessage: String?

    private var existingImage: FormattingState.Image? { controller.formatting.image }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    PhotosPicker(selection: $photo, matching: .images) {
                        Label(String(localized: "Choose from Photos", bundle: .module), systemImage: "photo.on.rectangle")
                    }
                    .disabled(isProcessing)
                } footer: {
                    if isProcessing {
                        HStack(spacing: 8) {
                            ProgressView()
                            Text("Preparing image…", bundle: .module)
                        }
                    } else if let errorMessage {
                        Text(errorMessage).foregroundStyle(.red)
                    }
                }

                Section {
                    TextField(String(localized: "Image URL", bundle: .module), text: $source, prompt: Text(verbatim: "https://example.com/image.jpg"))
                        .keyboardType(.URL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    TextField(String(localized: "Description", bundle: .module), text: $alt, prompt: Text("Describe the image for VoiceOver", bundle: .module))
                }
            }
            .navigationTitle(existingImage == nil ? Text("Insert Image", bundle: .module) : Text("Edit Image", bundle: .module))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(role: .cancel) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(role: .confirm) {
                        controller.setImage(source: source.trimmingCharacters(in: .whitespaces), alt: alt)
                        dismiss()
                    }
                    .disabled(source.trimmingCharacters(in: .whitespaces).isEmpty || isProcessing)
                }
            }
        }
        .onAppear {
            // Don't pre-fill huge data: URIs into a text field.
            if let existingImage, !existingImage.src.hasPrefix("data:") { source = existingImage.src }
            alt = existingImage?.alt ?? ""
        }
        .task(id: photo) {
            guard let photo else { return }
            await insert(photo)
        }
    }

    private func insert(_ item: PhotosPickerItem) async {
        isProcessing = true
        errorMessage = nil
        defer { isProcessing = false }
        do {
            guard let data = try await item.loadTransferable(type: Data.self) else {
                throw ImageProcessing.Failure.unreadable
            }
            // Returns false if the sheet was cancelled meanwhile; then nothing is inserted.
            if try await ImageProcessing.insertPhoto(data, alt: alt, into: controller, uploader: uploader) {
                dismiss()
            }
        } catch is CancellationError {
            return
        } catch ImageProcessing.Failure.unreadable {
            errorMessage = String(localized: "That photo couldn't be read.", bundle: .module)
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
