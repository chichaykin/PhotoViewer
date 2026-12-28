import PhotoCoachCore
import SwiftUI

struct SessionSummaryView: View {
    @Bindable var viewModel: ViewerViewModel

    var body: some View {
        let s = viewModel.strings

        VStack(alignment: .leading, spacing: 18) {
            // Header
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(s.summaryTitle)
                        .font(.system(size: 20, weight: .semibold))
                        .foregroundStyle(.white)

                    if let folderName = viewModel.folderURL?.lastPathComponent {
                        Text(folderName)
                            .font(.system(size: 12.5))
                            .foregroundStyle(.white.opacity(0.6))
                    }
                }

                Spacer(minLength: 0)

                Button {
                    viewModel.isSessionSummaryPresented = false
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 18))
                        .foregroundStyle(.white.opacity(0.55))
                }
                .buttonStyle(.plain)
                .help(s.summaryCloseHelp)
            }

            if let summary = viewModel.sessionSummary {
                if !summary.isScanComplete {
                    VStack(alignment: .leading, spacing: 5) {
                        HStack {
                            Text(s.summaryScanning)
                                .font(.system(size: 11.5))
                                .foregroundStyle(.white.opacity(0.75))
                            Spacer()
                            Text("\(summary.scannedPhotos) / \(summary.totalPhotos)")
                                .font(.system(size: 11.5, design: .monospaced))
                                .foregroundStyle(.white.opacity(0.65))
                        }
                        ProgressView(value: summary.scanProgress)
                            .tint(Color.accentColor)
                    }
                }

                // 4 stat tiles
                HStack(spacing: 10) {
                    SummaryStatTile(label: s.summaryStatFrames, value: "\(summary.totalPhotos)")
                    SummaryStatTile(
                        label: s.summaryStatIssues,
                        value: "\(summary.photosWithActionableIssues)",
                        accentColor: summary.photosWithActionableIssues > 0 ? Color.orange : Color(red: 0.22, green: 0.82, blue: 0.45)
                    )
                    SummaryStatTile(
                        label: s.summaryStatMedianISO,
                        value: summary.medianISO.map { "\($0)" } ?? "—"
                    )
                    SummaryStatTile(
                        label: s.summaryStatOptics,
                        value: opticsSummaryText(summary, language: s.language)
                    )
                }

                Divider().overlay(.white.opacity(0.1))

                // Top issues
                VStack(alignment: .leading, spacing: 10) {
                    Text(s.summaryTopIssuesHeader)
                        .font(.system(size: 10.5, weight: .bold))
                        .tracking(0.6)
                        .foregroundStyle(.white.opacity(0.48))

                    if summary.topIssues.isEmpty {
                        HStack(spacing: 10) {
                            Image(systemName: "checkmark.seal.fill")
                                .font(.system(size: 20))
                                .foregroundStyle(Color(red: 0.22, green: 0.82, blue: 0.45))
                            Text(s.summaryNoIssues)
                                .font(.system(size: 13))
                                .foregroundStyle(.white.opacity(0.85))
                        }
                        .padding(.vertical, 16)
                    } else {
                        ScrollView(.vertical, showsIndicators: false) {
                            VStack(spacing: 10) {
                                ForEach(summary.topIssues) { issue in
                                    IssueRowView(
                                        issue: issue,
                                        totalPhotos: max(1, summary.scannedPhotos),
                                        strings: s,
                                        onJump: {
                                            viewModel.selectFirstAsset(withCategory: issue.category)
                                        }
                                    )
                                }
                            }
                        }
                        .frame(maxHeight: 260)
                    }
                }

                // Footer
                HStack {
                    Text(s.summaryFootnote)
                        .font(.system(size: 10.5))
                        .foregroundStyle(.white.opacity(0.48))
                        .fixedSize(horizontal: false, vertical: true)

                    Spacer(minLength: 12)

                    if summary.photosWithActionableIssues > 0 {
                        Button {
                            viewModel.filmstripFilter = viewModel.filmstripFilter == .issues ? .all : .issues
                            viewModel.isSessionSummaryPresented = false
                        } label: {
                            Text(viewModel.filmstripFilter == .issues ? s.summaryShowAllButton : s.summaryShowIssuesButton)
                        }
                        .buttonStyle(.borderedProminent)
                        .help(s.summaryFilterToggleHelp)
                    }
                }
            } else {
                Text(s.summaryNoData)
                    .font(.system(size: 13))
                    .foregroundStyle(.white.opacity(0.6))
                    .padding(.vertical, 24)
            }
        }
        .padding(22)
        .frame(width: 580)
        .frame(minHeight: 380)
        .background(Color(red: 0.11, green: 0.11, blue: 0.12))
    }

    private func opticsSummaryText(_ summary: SessionSummary, language: ResolvedLanguage) -> String {
        let unit = language == .russian ? "мм" : "mm"
        let parts = [
            summary.mostCommonFocalLength35mm.map { "\($0) \(unit)" },
            summary.mostUsedAperture
        ].compactMap { $0 }
        return parts.isEmpty ? "—" : parts.joined(separator: " · ")
    }
}

private struct SummaryStatTile: View {
    let label: String
    let value: String
    var accentColor: Color = .white

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label)
                .font(.system(size: 10.5))
                .foregroundStyle(.white.opacity(0.55))
            Text(value)
                .font(.system(size: 16, weight: .semibold, design: .monospaced))
                .foregroundStyle(accentColor)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(.white.opacity(0.08), lineWidth: 1)
        )
    }
}

private struct IssueRowView: View {
    let issue: FolderIssueCount
    let totalPhotos: Int
    let strings: AppStrings
    let onJump: () -> Void

    private var fraction: Double {
        min(1.0, Double(issue.affectedFramesCount) / Double(max(1, totalPhotos)))
    }

    private var barColor: Color {
        issue.criticalCount > 0
            ? Color(red: 1.0, green: 0.30, blue: 0.26)
            : Color(red: 1.0, green: 0.68, blue: 0.20)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .center, spacing: 8) {
                Text(issue.category.localizedName(in: strings.language))
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundStyle(.white)

                Spacer(minLength: 0)

                Text(strings.t("\(issue.affectedFramesCount) из \(totalPhotos)", "\(issue.affectedFramesCount) of \(totalPhotos)"))
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(.white.opacity(0.72))

                Button(strings.summaryJumpButton, action: onJump)
                    .font(.system(size: 11, weight: .semibold))
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .help(strings.summaryJumpHelp)
            }

            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(.white.opacity(0.1))
                    Capsule()
                        .fill(barColor)
                        .frame(width: max(6, geo.size.width * fraction))
                }
            }
            .frame(height: 5)

            if !issue.sampleTip.isEmpty {
                Text(issue.sampleTip)
                    .font(.system(size: 11))
                    .foregroundStyle(.white.opacity(0.65))
                    .lineLimit(2)
            }
        }
        .padding(11)
        .background(.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(.white.opacity(0.08), lineWidth: 1)
        )
    }
}
