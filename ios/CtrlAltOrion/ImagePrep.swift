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

    /// The photo turned upright at its pixel size, with no orientation tag left.
    static func upright(_ image: UIImage) -> UIImage? {
        let size = CGSize(width: image.size.width * image.scale, height: image.size.height * image.scale)
        guard size.width > 0, size.height > 0 else { return nil }
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        return UIGraphicsImageRenderer(size: size, format: format).image { _ in
            image.draw(in: CGRect(origin: .zero, size: size))
        }
    }

    /// Square crop of the photo as it sits in the crop frame.
    /// `zoom` 1 fills the square with the photo. `offset` is the photo's shift
    /// from the centre, in view points. `viewSide` is the square's side in points.
    static func cropSquare(_ data: Data, zoom: CGFloat, offset: CGSize, viewSide: CGFloat, side: CGFloat = 1024) throws -> Data {
        let source = try image(data)
        guard let up = upright(source), let cg = up.cgImage, cg.width > 0, cg.height > 0 else {
            throw ApiError(status: 400, message: "That photo couldn't be read.")
        }
        let w = CGFloat(cg.width)
        let h = CGFloat(cg.height)
        let k = (viewSide / min(w, h)) * max(zoom, 1)
        let cropSide = min(viewSide / k, min(w, h))
        let maxX = max(0, w - cropSide)
        let maxY = max(0, h - cropSide)
        let x0 = min(max(0, w / 2 - (viewSide / 2 + offset.width) / k), maxX)
        let y0 = min(max(0, h / 2 - (viewSide / 2 + offset.height) / k), maxY)
        guard let cropped = cg.cropping(to: CGRect(x: x0, y: y0, width: cropSide, height: cropSide)) else {
            throw ApiError(status: 400, message: "That photo couldn't be prepared.")
        }
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        let target = CGSize(width: side, height: side)
        let out = UIGraphicsImageRenderer(size: target, format: format).image { _ in
            UIImage(cgImage: cropped).draw(in: CGRect(origin: .zero, size: target))
        }
        guard let jpeg = out.jpegData(compressionQuality: 0.85) else {
            throw ApiError(status: 400, message: "That photo couldn't be prepared.")
        }
        return jpeg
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
