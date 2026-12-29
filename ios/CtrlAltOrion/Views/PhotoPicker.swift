import PhotosUI
import SwiftUI
import UniformTypeIdentifiers

/// Single-photo picker backed by PHPickerViewController.
/// Loads the chosen photo as raw data (JPEG, HEIC or PNG) so ImagePrep can turn it into JPEG.
struct PhotoPicker: UIViewControllerRepresentable {
    var onPick: (Data) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(onPick: onPick) }

    func makeUIViewController(context: Context) -> PHPickerViewController {
        var config = PHPickerConfiguration(photoLibrary: .shared())
        config.filter = .images
        config.selectionLimit = 1
        config.preferredAssetRepresentationMode = .compatible
        let picker = PHPickerViewController(configuration: config)
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ uiViewController: PHPickerViewController, context: Context) {}

    final class Coordinator: NSObject, PHPickerViewControllerDelegate {
        let onPick: (Data) -> Void

        init(onPick: @escaping (Data) -> Void) {
            self.onPick = onPick
        }

        func picker(_ picker: PHPickerViewController, didFinishPicking results: [PHPickerResult]) {
            picker.dismiss(animated: true)
            guard let provider = results.first?.itemProvider else { return }
            let callback = onPick
            if provider.hasItemConformingToTypeIdentifier(UTType.image.identifier) {
                provider.loadDataRepresentation(forTypeIdentifier: UTType.image.identifier) { data, _ in
                    if let data, !data.isEmpty {
                        DispatchQueue.main.async { callback(data) }
                        return
                    }
                    Self.loadImage(provider, callback)
                }
            } else {
                Self.loadImage(provider, callback)
            }
        }

        /// Fallback for providers that only load a UIImage (for example edited or cloud photos).
        private static func loadImage(_ provider: NSItemProvider, _ callback: @escaping (Data) -> Void) {
            guard provider.canLoadObject(ofClass: UIImage.self) else { return }
            provider.loadObject(ofClass: UIImage.self) { object, _ in
                guard let image = object as? UIImage, let data = image.jpegData(compressionQuality: 0.92) else { return }
                DispatchQueue.main.async { callback(data) }
            }
        }
    }
}
