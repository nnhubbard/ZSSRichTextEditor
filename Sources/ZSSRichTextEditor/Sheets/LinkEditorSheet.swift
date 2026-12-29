import SwiftUI

struct LinkEditorSheet: View {
    let controller: RichTextEditorController

    @Environment(\.dismiss) private var dismiss
    @State private var url = ""
    @State private var title = ""
    @State private var isInvalid = false

    private var existingLink: FormattingState.Link? { controller.formatting.link }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField(String(localized: "URL", bundle: .module), text: $url, prompt: Text(verbatim: "https://example.com"))
                        .keyboardType(.URL)
                        .textContentType(.URL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .submitLabel(.done)
                        .onSubmit(save)
                    TextField(String(localized: "Title", bundle: .module), text: $title, prompt: Text("Optional", bundle: .module))
                } footer: {
                    if isInvalid {
                        Text("Enter a web address, email address or phone link.", bundle: .module)
                            .foregroundStyle(.red)
                    }
                }

                if existingLink != nil {
                    Section {
                        Button(String(localized: "Remove Link", bundle: .module), role: .destructive) {
                            controller.perform(.removeLink)
                            dismiss()
                        }
                    }
                }
            }
            .navigationTitle(existingLink == nil ? Text("Insert Link", bundle: .module) : Text("Edit Link", bundle: .module))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(role: .cancel) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(role: .confirm, action: save)
                        .disabled(url.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
        }
        .onAppear {
            url = existingLink?.href ?? ""
            title = existingLink?.title ?? ""
        }
        .onChange(of: url) { isInvalid = false }
    }

    private func save() {
        if controller.setLink(url: url, title: title) {
            dismiss()
        } else {
            isInvalid = true
        }
    }
}
