import UIKit

/// Photos from the library can be HEIC and huge. Both networks take JPEG.
enum ImagePrep {
    private static func image(_ data: Data) throws -> UIImage {
        guard let image = UIImage(data: data), image.size.width > 0, image.size.height > 0 else {
            throw ApiError(status: 400, message: "That photo couldn't be read.")
        }
        return image
    }

    /// A JPEG no larger than `maxSide` on its long edge, upright.
    static func jpeg(_ data: Data, maxSide: CGFloat = 2048, quality: CGFloat = 0.85) throws -> Data {
        let source = try image(data)
        let scale = min(1, maxSide / max(source.size.width, source.size.height))
        let size = CGSize(width: (source.size.width * scale).rounded(), height: (source.size.height * scale).rounded())
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        let rendered = UIGraphicsImageRenderer(size: size, format: format).image { _ in
            source.draw(in: CGRect(origin: .zero, size: size))
        }
        guard let out = rendered.jpegData(compressionQuality: quality) else {
            throw ApiError(status: 400, message: "That photo couldn't be prepared.")
        }
        return out
    }

    /// Centre-cropped square thumbnail (Sniffies wants 120×120 beside each profile photo).
    static func thumbnail(_ data: Data, side: CGFloat = 120) throws -> Data {
        let source = try image(data)
        let crop = min(source.size.width, source.size.height)
        let scale = side / crop
        let drawn = CGSize(width: source.size.width * scale, height: source.size.height * scale)
        let origin = CGPoint(x: (side - drawn.width) / 2, y: (side - drawn.height) / 2)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        let rendered = UIGraphicsImageRenderer(size: CGSize(width: side, height: side), format: format).image { _ in
            source.draw(in: CGRect(origin: origin, size: drawn))
        }
        guard let out = rendered.jpegData(compressionQuality: 0.75) else {
            throw ApiError(status: 400, message: "That photo couldn't be prepared.")
        }
        return out
    }
}
