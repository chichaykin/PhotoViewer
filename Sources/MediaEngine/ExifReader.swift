import Foundation
import ImageIO
import PhotoCoachCore

public enum ExifReader {
    public static func readMetadata(for asset: PhotoAsset) -> PhotoMetadata {
        let primary = readMetadata(url: asset.metadataURL)
        if asset.isPairedRawAndJpeg && !primary.hasShootingMetadata {
            let fallback = readMetadata(url: asset.displayURL)
            if fallback.hasShootingMetadata {
                return fallback
            }
        }
        return primary
    }

    public static func readMetadata(url: URL) -> PhotoMetadata {
        let sourceOptions: [CFString: Any] = [kCGImageSourceShouldCache: false]
        guard let source = CGImageSourceCreateWithURL(url as CFURL, sourceOptions as CFDictionary),
              let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any] else {
            return PhotoMetadata()
        }

        let exif = properties[kCGImagePropertyExifDictionary] as? [CFString: Any]
        let exifAux = properties[kCGImagePropertyExifAuxDictionary] as? [CFString: Any]
        let tiff = properties[kCGImagePropertyTIFFDictionary] as? [CFString: Any]

        let exposureTime: Double? = {
            if let direct = doubleValue(exif?[kCGImagePropertyExifExposureTime]), direct > 0 {
                return direct
            }
            if let apex = doubleValue(exif?[kCGImagePropertyExifShutterSpeedValue]) {
                let computed = pow(2.0, -apex)
                return computed.isFinite && computed > 0 ? computed : nil
            }
            return nil
        }()

        let fNumber: Double? = {
            if let direct = doubleValue(exif?[kCGImagePropertyExifFNumber]), direct > 0 {
                return direct
            }
            if let apex = doubleValue(exif?[kCGImagePropertyExifApertureValue]) {
                let computed = pow(2.0, apex / 2.0)
                return computed.isFinite && computed > 0 ? computed : nil
            }
            return nil
        }()

        let iso: Int? = {
            if let ratings = exif?[kCGImagePropertyExifISOSpeedRatings] as? [NSNumber],
               let first = ratings.first {
                let value = first.intValue
                return value > 0 ? value : nil
            }
            if let single = intValue(exif?[kCGImagePropertyExifISOSpeedRatings]), single > 0 {
                return single
            }
            return nil
        }()

        let exposureBiasEV = doubleValue(exif?[kCGImagePropertyExifExposureBiasValue])
        let focalLengthMM = doubleValue(exif?[kCGImagePropertyExifFocalLength])
        let focalLength35mmEq = intValue(exif?[kCGImagePropertyExifFocalLenIn35mmFilm])

        let lensModel = cleanedString(exif?[kCGImagePropertyExifLensModel])
            ?? cleanedString(exifAux?[kCGImagePropertyExifAuxLensModel])
        let lensMake = cleanedString(exif?[kCGImagePropertyExifLensMake])

        let maxApertureFNumber: Double? = {
            if let apex = doubleValue(exif?[kCGImagePropertyExifMaxApertureValue]) {
                let computed = pow(2.0, apex / 2.0)
                if computed.isFinite && (0.7...32.0).contains(computed) {
                    return computed
                }
            }
            return lensModel.flatMap(PhotoMetadata.parseMaxApertureFromLensModel)
        }()

        let meteringMode = intValue(exif?[kCGImagePropertyExifMeteringMode]).flatMap(MeteringMode.init(rawValue:))
        let exposureProgram = intValue(exif?[kCGImagePropertyExifExposureProgram]).flatMap(ExposureProgram.init(rawValue:))
        let flashFired = intValue(exif?[kCGImagePropertyExifFlash]).map { ($0 & 0x1) != 0 }
        let whiteBalanceAuto = intValue(exif?[kCGImagePropertyExifWhiteBalance]).map { $0 == 0 }

        let cameraMake = cleanedString(tiff?[kCGImagePropertyTIFFMake])
        let cameraModel = cleanedString(tiff?[kCGImagePropertyTIFFModel])

        let captureDateString = cleanedString(exif?[kCGImagePropertyExifDateTimeOriginal])
            ?? cleanedString(exif?[kCGImagePropertyExifDateTimeDigitized])
            ?? cleanedString(tiff?[kCGImagePropertyTIFFDateTime])
        let captureDate = captureDateString.flatMap(parseExifDate)

        let pixelSize = ImageDecoder.readPixelSize(source: source)
        let colorProfileName = cleanedString(properties[kCGImagePropertyProfileName])

        return PhotoMetadata(
            exposureTimeSeconds: exposureTime,
            fNumber: fNumber,
            iso: iso,
            exposureBiasEV: exposureBiasEV,
            focalLengthMM: focalLengthMM,
            focalLength35mmEq: focalLength35mmEq,
            maxApertureFNumber: maxApertureFNumber,
            meteringMode: meteringMode,
            exposureProgram: exposureProgram,
            flashFired: flashFired,
            whiteBalanceAuto: whiteBalanceAuto,
            cameraMake: cameraMake,
            cameraModel: cameraModel,
            lensMake: lensMake,
            lensModel: lensModel,
            captureDate: captureDate,
            pixelWidth: pixelSize.map { Int($0.width.rounded()) },
            pixelHeight: pixelSize.map { Int($0.height.rounded()) },
            colorProfileName: colorProfileName
        )
    }

    private static func doubleValue(_ raw: Any?) -> Double? {
        if let number = raw as? NSNumber {
            let value = number.doubleValue
            return value.isFinite ? value : nil
        }
        return nil
    }

    private static func intValue(_ raw: Any?) -> Int? {
        if let number = raw as? NSNumber {
            return number.intValue
        }
        return nil
    }

    private static func cleanedString(_ raw: Any?) -> String? {
        guard let string = raw as? String else { return nil }
        let trimmed = string
            .replacingOccurrences(of: "\0", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    private static func parseExifDate(_ raw: String) -> Date? {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.dateFormat = "yyyy:MM:dd HH:mm:ss"
        return formatter.date(from: raw)
    }
}
