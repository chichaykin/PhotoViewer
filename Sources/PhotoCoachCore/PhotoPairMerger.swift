import Foundation

public enum PhotoPairMerger {
    private struct GroupKey: Hashable {
        let directoryPath: String
        let lowercasedStem: String
    }

    private struct ClassifiedEntry {
        let entry: FileEntry
        let kind: PhotoFormatKind
    }

    public static func merge(entries: [FileEntry]) -> [PhotoAsset] {
        var groups: [GroupKey: [ClassifiedEntry]] = [:]

        for entry in entries {
            guard let kind = SupportedImageFormats.kind(forExtension: entry.url.pathExtension) else {
                continue
            }
            let key = GroupKey(
                directoryPath: entry.url.deletingLastPathComponent().standardizedFileURL.path,
                lowercasedStem: entry.url.deletingPathExtension().lastPathComponent.lowercased()
            )
            groups[key, default: []].append(ClassifiedEntry(entry: entry, kind: kind))
        }

        var result: [PhotoAsset] = []
        result.reserveCapacity(groups.count)

        for (key, items) in groups {
            var raws = items
                .filter { $0.kind == .raw }
                .sorted { $0.entry.url.lastPathComponent.localizedStandardCompare($1.entry.url.lastPathComponent) == .orderedAscending }

            // Prefer JPEG over HEIC when pairing with RAW.
            var companions = items
                .filter { $0.kind == .jpeg || $0.kind == .heic }
                .sorted { lhs, rhs in
                    if lhs.kind != rhs.kind {
                        return lhs.kind == .jpeg
                    }
                    return lhs.entry.url.lastPathComponent.localizedStandardCompare(rhs.entry.url.lastPathComponent) == .orderedAscending
                }

            let others = items
                .filter { $0.kind != .raw && $0.kind != .jpeg && $0.kind != .heic }
                .sorted { $0.entry.url.lastPathComponent.localizedStandardCompare($1.entry.url.lastPathComponent) == .orderedAscending }

            var pairIndex = 0
            while !raws.isEmpty && !companions.isEmpty {
                let raw = raws.removeFirst()
                let companion = companions.removeFirst()
                let stem = companion.entry.url.deletingPathExtension().lastPathComponent
                let latestDate = [raw.entry.modificationDate, companion.entry.modificationDate]
                    .compactMap { $0 }
                    .max()
                let idSuffix = pairIndex == 0 ? "" : "#\(pairIndex)"
                pairIndex += 1

                result.append(
                    PhotoAsset(
                        id: "\(key.directoryPath)/\(key.lowercasedStem)::pair\(idSuffix)",
                        displayName: stem,
                        rawURL: raw.entry.url,
                        jpegURL: companion.entry.url,
                        primaryKind: .raw,
                        fileSizeBytes: raw.entry.fileSizeBytes + companion.entry.fileSizeBytes,
                        modificationDate: latestDate
                    )
                )
            }

            for raw in raws {
                result.append(makeStandaloneAsset(from: raw, directoryPath: key.directoryPath))
            }

            for companion in companions {
                result.append(makeStandaloneAsset(from: companion, directoryPath: key.directoryPath))
            }

            for other in others {
                result.append(makeStandaloneAsset(from: other, directoryPath: key.directoryPath))
            }
        }

        sort(&result)

        return result
    }

    public static func standaloneAsset(for entry: FileEntry) -> PhotoAsset? {
        guard let kind = SupportedImageFormats.kind(forExtension: entry.url.pathExtension) else {
            return nil
        }
        let directoryPath = entry.url.deletingLastPathComponent().standardizedFileURL.path
        return makeStandaloneAsset(from: ClassifiedEntry(entry: entry, kind: kind), directoryPath: directoryPath)
    }

    public static func sort(_ assets: inout [PhotoAsset]) {
        assets.sort { lhs, rhs in
            let lhsDir = lhs.displayURL.deletingLastPathComponent().standardizedFileURL.path
            let rhsDir = rhs.displayURL.deletingLastPathComponent().standardizedFileURL.path
            if lhsDir != rhsDir {
                return lhsDir.localizedStandardCompare(rhsDir) == .orderedAscending
            }
            let lhsStem = lhs.displayURL.deletingPathExtension().lastPathComponent
            let rhsStem = rhs.displayURL.deletingPathExtension().lastPathComponent
            let stemOrder = lhsStem.localizedStandardCompare(rhsStem)
            if stemOrder != .orderedSame {
                return stemOrder == .orderedAscending
            }
            let primary = lhs.displayName.localizedStandardCompare(rhs.displayName)
            if primary != .orderedSame {
                return primary == .orderedAscending
            }
            return lhs.displayURL.lastPathComponent.localizedStandardCompare(rhs.displayURL.lastPathComponent) == .orderedAscending
        }
    }

    private static func makeStandaloneAsset(from item: ClassifiedEntry, directoryPath: String) -> PhotoAsset {
        let filename = item.entry.url.lastPathComponent
        let isRaw = item.kind == .raw
        return PhotoAsset(
            id: "\(directoryPath)/\(filename.lowercased())",
            displayName: filename,
            rawURL: isRaw ? item.entry.url : nil,
            jpegURL: isRaw ? nil : item.entry.url,
            primaryKind: item.kind,
            fileSizeBytes: item.entry.fileSizeBytes,
            modificationDate: item.entry.modificationDate
        )
    }
}
