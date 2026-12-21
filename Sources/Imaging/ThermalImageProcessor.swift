import CoreGraphics
import CoreImage
import UIKit

enum DitherAlgorithm: String, CaseIterable, Identifiable {
    case atkinson = "图文模式"
    case floydSteinberg = "照片模式"
    case threshold = "文字模式"
    case bayer = "复古网点"

    var id: String { rawValue }

    var subtitle: String {
        switch self {
        case .atkinson: return "高光干净不糊黑，适合截图、漫画与图文"
        case .floydSteinberg: return "明暗过渡细腻，适合人像与风景照片"
        case .threshold: return "自动提亮去灰底，适合文档、错题与单据"
        case .bayer: return "颗粒网点质感，适合手账与复古插画"
        }
    }

    var recommendedThreshold: Int {
        switch self {
        case .atkinson: return 148
        case .floydSteinberg: return 136
        case .threshold: return 168
        case .bayer: return 145
        }
    }

    var recommendedBrightness: Double {
        switch self {
        case .atkinson: return 0.0
        case .floydSteinberg: return 0.04
        case .threshold: return 0.14
        case .bayer: return 0.0
        }
    }

    var recommendedContrast: Double {
        switch self {
        case .atkinson: return 1.05
        case .floydSteinberg: return 1.15
        case .threshold: return 1.55
        case .bayer: return 1.10
        }
    }
}

struct ThermalProcessOptions: Equatable {
    var targetWidth: Int = 576
    var algorithm: DitherAlgorithm = .atkinson
    var threshold: Int = 148      // 0...255
    var brightness: Double = 0.0  // -0.5...0.5
    var contrast: Double = 1.0    // 0.5...2.0
    var invert: Bool = false
    var rotate90Clockwise: Bool = false
}

struct ThermalPrintJob {
    let bitmapData: Data
    let widthPixels: Int
    let widthBytes: Int
    let heightLines: Int
    let previewImage: UIImage
}

enum ThermalImageProcessor {
    private static let bayer4x4: [[Int]] = [
        [ 0,  8,  2, 10],
        [12,  4, 14,  6],
        [ 3, 11,  1,  9],
        [15,  7, 13,  5]
    ]

    /// Convert any UIImage into a Paperang-ready 1-bit monochrome bitmap and WYSIWYG preview image.
    static func process(_ source: UIImage, options: ThermalProcessOptions) -> ThermalPrintJob? {
        let normalized = normalizeOrientation(source)
        let working = options.rotate90Clockwise ? rotateClockwise(normalized) : normalized
        guard let cgSource = working.cgImage else { return nil }

        let targetWidth = max(8, (options.targetWidth / 8) * 8)
        let scale = CGFloat(targetWidth) / CGFloat(cgSource.width)
        let targetHeight = max(1, Int(round(CGFloat(cgSource.height) * scale)))

        // Draw onto an opaque white RGBA buffer to flatten transparency cleanly
        let bytesPerPixel = 4
        let rgbaRowBytes = targetWidth * bytesPerPixel
        var rgba = [UInt8](repeating: 255, count: rgbaRowBytes * targetHeight)
        let colorSpace = CGColorSpaceCreateDeviceRGB()

        guard let ctx = CGContext(
            data: &rgba,
            width: targetWidth,
            height: targetHeight,
            bitsPerComponent: 8,
            bytesPerRow: rgbaRowBytes,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue
        ) else {
            return nil
        }

        ctx.setFillColor(UIColor.white.cgColor)
        ctx.fill(CGRect(x: 0, y: 0, width: targetWidth, height: targetHeight))
        ctx.interpolationQuality = .high
        ctx.draw(cgSource, in: CGRect(x: 0, y: 0, width: targetWidth, height: targetHeight))

        // Extract luminance with brightness & contrast adjustments
        let pixelCount = targetWidth * targetHeight
        var gray = [Float](repeating: 255.0, count: pixelCount)
        let contrast = Float(options.contrast)
        let brightnessOffset = Float(options.brightness * 255.0)

        for i in 0..<pixelCount {
            let base = i * 4
            let r = Float(rgba[base])
            let g = Float(rgba[base + 1])
            let b = Float(rgba[base + 2])
            var luma = 0.299 * r + 0.587 * g + 0.114 * b
            luma = (luma - 128.0) * contrast + 128.0 + brightnessOffset
            if options.invert {
                luma = 255.0 - luma
            }
            gray[i] = max(0.0, min(255.0, luma))
        }

        // Binarize to blackMask (true = black / heat dot, false = white)
        var blackMask = [Bool](repeating: false, count: pixelCount)
        let thresh = Float(options.threshold)

        switch options.algorithm {
        case .threshold:
            for i in 0..<pixelCount {
                blackMask[i] = gray[i] < thresh
            }

        case .bayer:
            for y in 0..<targetHeight {
                let rowOffset = y * targetWidth
                let bayerRow = bayer4x4[y & 3]
                for x in 0..<targetWidth {
                    let bayerVal = (Float(bayerRow[x & 3]) + 0.5) * (255.0 / 16.0)
                    let adjustedThresh = (bayerVal + thresh) * 0.5
                    blackMask[rowOffset + x] = gray[rowOffset + x] < adjustedThresh
                }
            }

        case .floydSteinberg:
            for y in 0..<targetHeight {
                let row = y * targetWidth
                for x in 0..<targetWidth {
                    let idx = row + x
                    let oldPixel = gray[idx]
                    let isBlack = oldPixel < thresh
                    blackMask[idx] = isBlack
                    let newPixel: Float = isBlack ? 0.0 : 255.0
                    let err = oldPixel - newPixel

                    if x + 1 < targetWidth {
                        gray[idx + 1] += err * (7.0 / 16.0)
                    }
                    if y + 1 < targetHeight {
                        let nextRow = row + targetWidth
                        if x > 0 { gray[nextRow + x - 1] += err * (3.0 / 16.0) }
                        gray[nextRow + x] += err * (5.0 / 16.0)
                        if x + 1 < targetWidth { gray[nextRow + x + 1] += err * (1.0 / 16.0) }
                    }
                }
            }

        case .atkinson:
            for y in 0..<targetHeight {
                let row = y * targetWidth
                for x in 0..<targetWidth {
                    let idx = row + x
                    let oldPixel = gray[idx]
                    let isBlack = oldPixel < thresh
                    blackMask[idx] = isBlack
                    let newPixel: Float = isBlack ? 0.0 : 255.0
                    let err = (oldPixel - newPixel) / 8.0

                    if x + 1 < targetWidth { gray[idx + 1] += err }
                    if x + 2 < targetWidth { gray[idx + 2] += err }
                    if y + 1 < targetHeight {
                        let r1 = row + targetWidth
                        if x > 0 { gray[r1 + x - 1] += err }
                        gray[r1 + x] += err
                        if x + 1 < targetWidth { gray[r1 + x + 1] += err }
                    }
                    if y + 2 < targetHeight {
                        let r2 = row + targetWidth * 2
                        gray[r2 + x] += err
                    }
                }
            }
        }

        // Pack into Paperang MSB-first bitmap (1 = black, 0 = white) and preview RGBA
        let widthBytes = targetWidth / 8
        var bitmap = Data(count: widthBytes * targetHeight)
        var previewGray = [UInt8](repeating: 255, count: pixelCount)

        bitmap.withUnsafeMutableBytes { rawPtr in
            guard let dst = rawPtr.bindMemory(to: UInt8.self).baseAddress else { return }
            for y in 0..<targetHeight {
                let srcRow = y * targetWidth
                let dstRow = y * widthBytes
                for bx in 0..<widthBytes {
                    var byte: UInt8 = 0
                    let baseX = bx * 8
                    for bit in 0..<8 {
                        let pxIdx = srcRow + baseX + bit
                        if blackMask[pxIdx] {
                            byte |= (1 << (7 - bit))
                            previewGray[pxIdx] = 22
                        } else {
                            previewGray[pxIdx] = 252
                        }
                    }
                    dst[dstRow + bx] = byte
                }
            }
        }

        let previewImage = makeGrayscaleImage(bytes: previewGray, width: targetWidth, height: targetHeight) ?? source
        return ThermalPrintJob(
            bitmapData: bitmap,
            widthPixels: targetWidth,
            widthBytes: widthBytes,
            heightLines: targetHeight,
            previewImage: previewImage
        )
    }

    /// Generate crisp QR or Code128 barcode receipt card at exact thermal printer width.
    static func renderCodeCard(
        content: String,
        isBarcode: Bool,
        title: String,
        subtitle: String,
        targetWidth: Int
    ) -> UIImage? {
        guard !content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
        let ciContext = CIContext(options: [.useSoftwareRenderer: false])

        let filterName = isBarcode ? "CICode128BarcodeGenerator" : "CIQRCodeGenerator"
        guard let filter = CIFilter(name: filterName),
              let data = content.data(using: .utf8) else { return nil }
        filter.setValue(data, forKey: "inputMessage")
        if !isBarcode {
            filter.setValue("M", forKey: "inputCorrectionLevel")
        }
        guard let output = filter.outputImage else { return nil }

        let padding: CGFloat = 28
        let codeMaxWidth = CGFloat(targetWidth) - padding * 2
        let codeTargetWidth: CGFloat = isBarcode ? codeMaxWidth : min(codeMaxWidth * 0.72, 380)
        let scaleX = floor(codeTargetWidth / output.extent.width)
        let safeScaleX = max(1, scaleX)
        let safeScaleY: CGFloat = isBarcode ? max(3, floor(150 / output.extent.height)) : safeScaleX

        let scaledCI = output.transformed(by: CGAffineTransform(scaleX: safeScaleX, y: safeScaleY))
        guard let cgCode = ciContext.createCGImage(scaledCI, from: scaledCI.extent) else { return nil }
        let codeSize = CGSize(width: CGFloat(cgCode.width), height: CGFloat(cgCode.height))

        let titleFont = UIFont.boldSystemFont(ofSize: targetWidth >= 500 ? 34 : 24)
        let subFont = UIFont.systemFont(ofSize: targetWidth >= 500 ? 24 : 18, weight: .medium)
        let cleanTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanSub = subtitle.trimmingCharacters(in: .whitespacesAndNewlines)

        let titleParagraph = NSMutableParagraphStyle()
        titleParagraph.alignment = .center
        let titleAttrs: [NSAttributedString.Key: Any] = [
            .font: titleFont,
            .foregroundColor: UIColor.black,
            .paragraphStyle: titleParagraph
        ]
        let subAttrs: [NSAttributedString.Key: Any] = [
            .font: subFont,
            .foregroundColor: UIColor.black,
            .paragraphStyle: titleParagraph
        ]

        let textMaxW = CGFloat(targetWidth) - padding * 2
        let titleRect = cleanTitle.isEmpty ? .zero : (cleanTitle as NSString).boundingRect(
            with: CGSize(width: textMaxW, height: 400),
            options: [.usesLineFragmentOrigin, .usesFontLeading],
            attributes: titleAttrs,
            context: nil
        )
        let subRect = cleanSub.isEmpty ? .zero : (cleanSub as NSString).boundingRect(
            with: CGSize(width: textMaxW, height: 600),
            options: [.usesLineFragmentOrigin, .usesFontLeading],
            attributes: subAttrs,
            context: nil
        )

        var totalHeight: CGFloat = padding
        if !cleanTitle.isEmpty { totalHeight += ceil(titleRect.height) + 18 }
        totalHeight += codeSize.height + 16
        if !cleanSub.isEmpty { totalHeight += ceil(subRect.height) + 12 }
        totalHeight += padding

        let format = UIGraphicsImageRendererFormat()
        format.scale = 1.0
        format.opaque = true
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: CGFloat(targetWidth), height: ceil(totalHeight)), format: format)

        return renderer.image { ctx in
            let cg = ctx.cgContext
            UIColor.white.setFill()
            cg.fill(CGRect(x: 0, y: 0, width: CGFloat(targetWidth), height: ceil(totalHeight)))

            var cursorY = padding
            if !cleanTitle.isEmpty {
                (cleanTitle as NSString).draw(
                    in: CGRect(x: padding, y: cursorY, width: textMaxW, height: ceil(titleRect.height) + 4),
                    withAttributes: titleAttrs
                )
                cursorY += ceil(titleRect.height) + 18
            }

            let codeX = floor((CGFloat(targetWidth) - codeSize.width) / 2.0)
            cg.interpolationQuality = .none
            UIImage(cgImage: cgCode).draw(in: CGRect(x: codeX, y: cursorY, width: codeSize.width, height: codeSize.height))
            cursorY += codeSize.height + 16

            if !cleanSub.isEmpty {
                (cleanSub as NSString).draw(
                    in: CGRect(x: padding, y: cursorY, width: textMaxW, height: ceil(subRect.height) + 4),
                    withAttributes: subAttrs
                )
            }
        }
    }

    // MARK: - Private Image Utilities
    private static func normalizeOrientation(_ image: UIImage) -> UIImage {
        if image.imageOrientation == .up { return image }
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1.0
        let renderer = UIGraphicsImageRenderer(size: image.size, format: format)
        return renderer.image { _ in
            image.draw(in: CGRect(origin: .zero, size: image.size))
        }
    }

    private static func rotateClockwise(_ image: UIImage) -> UIImage {
        let newSize = CGSize(width: image.size.height, height: image.size.width)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1.0
        let renderer = UIGraphicsImageRenderer(size: newSize, format: format)
        return renderer.image { ctx in
            let cg = ctx.cgContext
            cg.translateBy(x: newSize.width / 2, y: newSize.height / 2)
            cg.rotate(by: .pi / 2)
            image.draw(in: CGRect(x: -image.size.width / 2, y: -image.size.height / 2, width: image.size.width, height: image.size.height))
        }
    }

    private static func makeGrayscaleImage(bytes: [UInt8], width: Int, height: Int) -> UIImage? {
        let data = Data(bytes)
        guard let provider = CGDataProvider(data: data as CFData) else { return nil }
        let colorSpace = CGColorSpaceCreateDeviceGray()
        guard let cgImage = CGImage(
            width: width,
            height: height,
            bitsPerComponent: 8,
            bitsPerPixel: 8,
            bytesPerRow: width,
            space: colorSpace,
            bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.none.rawValue),
            provider: provider,
            decode: nil,
            shouldInterpolate: false,
            intent: .defaultIntent
        ) else {
            return nil
        }
        return UIImage(cgImage: cgImage, scale: 1.0, orientation: .up)
    }
}
