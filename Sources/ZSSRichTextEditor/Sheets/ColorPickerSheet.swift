import SwiftUI
import UIKit

/// Wraps `UIColorPickerViewController` so a color is applied once, when the user finishes choosing,
/// rather than on every drag of the sliders (which would flood the undo stack).
struct ColorPickerSheet: UIViewControllerRepresentable {
    let title: String
    let initialColor: UIColor
    let onSelect: (UIColor) -> Void

    func makeUIViewController(context: Context) -> UIColorPickerViewController {
        let picker = UIColorPickerViewController()
        picker.title = title
        picker.selectedColor = initialColor
        picker.supportsAlpha = false
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ picker: UIColorPickerViewController, context: Context) {
        context.coordinator.onSelect = onSelect
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(onSelect: onSelect)
    }

    final class Coordinator: NSObject, UIColorPickerViewControllerDelegate {
        var onSelect: (UIColor) -> Void

        init(onSelect: @escaping (UIColor) -> Void) {
            self.onSelect = onSelect
        }

        func colorPickerViewController(_ picker: UIColorPickerViewController, didSelect color: UIColor, continuously: Bool) {
            if !continuously { onSelect(color) }
        }
    }
}
