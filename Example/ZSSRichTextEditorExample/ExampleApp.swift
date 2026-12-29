import SwiftUI

@main
struct ExampleApp: App {
    var body: some Scene {
        WindowGroup {
            DemoList()
        }
    }
}

enum Demo: String, CaseIterable, Identifiable {
    case full, selective, customButtons, styling, placeholder, mentions, large

    var id: Self { self }

    var title: String {
        switch self {
        case .full: "Full Editor"
        case .selective: "Selective Toolbar"
        case .customButtons: "Custom Toolbar Buttons"
        case .styling: "Custom CSS and Tint"
        case .placeholder: "Placeholder"
        case .mentions: "Hashtags and Mentions"
        case .large: "Large Document"
        }
    }

    @ViewBuilder
    var view: some View {
        switch self {
        case .full: FullEditorDemo()
        case .selective: SelectiveToolbarDemo()
        case .customButtons: CustomButtonsDemo()
        case .styling: StylingDemo()
        case .placeholder: PlaceholderDemo()
        case .mentions: MentionsDemo()
        case .large: LargeDocumentDemo()
        }
    }
}

struct DemoList: View {
    // Launch with `-demo <name>` (e.g. `-demo full`) to open a demo directly, handy for UI tests and screenshots.
    @State private var path: [Demo] = UserDefaults.standard.string(forKey: "demo").flatMap(Demo.init(rawValue:)).map { [$0] } ?? []

    var body: some View {
        NavigationStack(path: $path) {
            List(Demo.allCases) { demo in
                NavigationLink(demo.title, value: demo)
            }
            .navigationTitle("ZSSRichTextEditor")
            .navigationDestination(for: Demo.self) { $0.view }
        }
    }
}
