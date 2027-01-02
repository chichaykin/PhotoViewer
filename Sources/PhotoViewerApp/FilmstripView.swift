import CoreGraphics
import PhotoCoachCore
import SwiftUI

struct FilmstripView: View {
    @Bindable var viewModel: ViewerViewModel

    var body: some View {
        let s = viewModel.strings

        VStack(spacing: 0) {
            // Top compact filter & culling actions bar
            HStack(spacing: 6) {
                FilmstripFilterPill(
                    title: s.filterPillTitle(.all),
                    count: viewModel.assets.count,
                    isSelected: viewModel.filmstripFilter == .all,
                    helpText: s.filterPillHelp(.all)
                ) {
                    viewModel.filmstripFilter = .all
                }

                FilmstripFilterPill(
                    title: s.filterPillTitle(.picks),
                    count: viewModel.picksCount,
                    accent: Color(red: 0.22, green: 0.85, blue: 0.48),
                    isSelected: viewModel.filmstripFilter == .picks,
                    helpText: s.filterPillHelp(.picks)
                ) {
                    viewModel.filmstripFilter = viewModel.filmstripFilter == .picks ? .all : .picks
                }

                FilmstripFilterPill(
                    title: s.filterPillTitle(.issues),
                    count: viewModel.folderIssueCount,
                    accent: Color(red: 1.0, green: 0.68, blue: 0.20),
                    isSelected: viewModel.filmstripFilter == .issues,
                    helpText: s.filterPillHelp(.issues)
                ) {
                    viewModel.filmstripFilter = viewModel.filmstripFilter == .issues ? .all : .issues
                }

                FilmstripFilterPill(
                    title: s.filterPillTitle(.rejects),
                    count: viewModel.rejectsCount,
                    accent: Color(red: 1.0, green: 0.30, blue: 0.26),
                    isSelected: viewModel.filmstripFilter == .rejects,
                    helpText: s.filterPillHelp(.rejects)
                ) {
                    viewModel.filmstripFilter = viewModel.filmstripFilter == .rejects ? .all : .rejects
                }

                Spacer(minLength: 8)

                if viewModel.picksCount > 0 {
                    Button {
                        viewModel.exportPickedAssetsToSelected()
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "folder.badge.checkmark")
                                .font(.system(size: 10.5))
                            Text(s.exportSelectedTitle(viewModel.picksCount))
                                .font(.system(size: 10.5, weight: .semibold))
                        }
                        .foregroundStyle(Color(red: 0.22, green: 0.85, blue: 0.48))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(Color(red: 0.22, green: 0.85, blue: 0.48).opacity(0.16), in: Capsule())
                    }
                    .buttonStyle(.plain)
                    .help(s.exportSelectedHelp)
                }

                if viewModel.rejectsCount > 0 {
                    Button {
                        viewModel.requestTrashRejected()
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "trash")
                                .font(.system(size: 10.5))
                            Text(s.trashRejectsTitle(viewModel.rejectsCount))
                                .font(.system(size: 10.5, weight: .semibold))
                        }
                        .foregroundStyle(Color(red: 1.0, green: 0.38, blue: 0.34))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(Color(red: 1.0, green: 0.30, blue: 0.26).opacity(0.16), in: Capsule())
                    }
                    .buttonStyle(.plain)
                    .help(s.trashRejectsHelp)
                }

                Button {
                    viewModel.isSessionSummaryPresented = true
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "chart.bar.doc.horizontal")
                            .font(.system(size: 10.5))
                        Text(s.summaryShortTitle)
                            .font(.system(size: 10.5, weight: .semibold))
                    }
                    .foregroundStyle(.white.opacity(0.88))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(.white.opacity(0.1), in: Capsule())
                }
                .buttonStyle(.plain)
                .help(s.sessionSummaryHelp)
            }
            .padding(.horizontal, 12)
            .padding(.top, 7)
            .padding(.bottom, 4)

            Divider()
                .overlay(.white.opacity(0.08))
                .padding(.horizontal, 10)

            ScrollViewReader { proxy in
                ScrollView(.horizontal, showsIndicators: false) {
                    let items = viewModel.filteredFilmstripItems
                    if items.isEmpty {
                        Text(emptyFilterMessage)
                            .font(.system(size: 12))
                            .foregroundStyle(.white.opacity(0.55))
                            .padding(.horizontal, 16)
                            .frame(height: 60)
                    } else {
                        LazyHStack(spacing: 8) {
                            ForEach(items, id: \.asset.id) { item in
                                FilmstripThumbnailCell(
                                    asset: item.asset,
                                    revision: viewModel.assetRevision(for: item.asset.id),
                                    isSelected: item.index == viewModel.selectedIndex,
                                    severity: viewModel.folderSeverities[item.asset.id],
                                    flag: viewModel.flag(for: item.asset),
                                    isEdited: viewModel.hasEdits(for: item.asset),
                                    hasAICritique: viewModel.hasAICritique(for: item.asset),
                                    isLoadingAI: viewModel.isLoadingAICoach(for: item.asset),
                                    strings: s,
                                    loadThumbnail: {
                                        await viewModel.thumbnail(for: item.asset)
                                    }
                                )
                                .id(item.asset.id)
                                .onTapGesture {
                                    viewModel.select(index: item.index)
                                }
                            }
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                    }
                }
                .onChange(of: viewModel.selectedIndex) { _, newIndex in
                    scrollToSelection(index: newIndex, proxy: proxy, animated: true)
                }
                .onAppear {
                    scrollToSelection(index: viewModel.selectedIndex, proxy: proxy, animated: false)
                }
            }
            .frame(height: 74)
        }
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(.white.opacity(0.14), lineWidth: 1)
        )
        .shadow(color: .black.opacity(0.45), radius: 18, y: 6)
        .padding(.horizontal, 18)
        .padding(.bottom, 14)
    }

    private var emptyFilterMessage: String {
        viewModel.strings.emptyFilterMessage(viewModel.filmstripFilter)
    }

    private func scrollToSelection(index: Int, proxy: ScrollViewProxy, animated: Bool) {
        guard viewModel.assets.indices.contains(index) else { return }
        let id = viewModel.assets[index].id
        if animated {
            withAnimation(.easeOut(duration: 0.18)) {
                proxy.scrollTo(id, anchor: .center)
            }
        } else {
            proxy.scrollTo(id, anchor: .center)
        }
    }
}

private struct FilmstripFilterPill: View {
    let title: String
    let count: Int
    var accent: Color = .white
    let isSelected: Bool
    let helpText: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 4) {
                Text(title)
                    .font(.system(size: 10.5, weight: isSelected ? .semibold : .medium))
                Text("\(count)")
                    .font(.system(size: 10, weight: .semibold, design: .monospaced))
                    .opacity(isSelected ? 0.8 : 0.55)
            }
            .foregroundStyle(isSelected ? .black : .white.opacity(0.84))
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(
                isSelected ? accent : Color.white.opacity(0.08),
                in: Capsule()
            )
        }
        .buttonStyle(.plain)
        .help(helpText)
    }
}

private struct FilmstripThumbnailCell: View {
    let asset: PhotoAsset
    let revision: Int
    let isSelected: Bool
    let severity: FindingSeverity?
    let flag: CullingFlag
    let isEdited: Bool
    let hasAICritique: Bool
    let isLoadingAI: Bool
    let strings: AppStrings
    let loadThumbnail: () async -> CGImage?

    @State private var thumbnail: CGImage?

    private var severityDotColor: Color? {
        guard let severity else { return nil }
        switch severity {
        case .critical:
            return Color(red: 1.0, green: 0.30, blue: 0.26)
        case .warning:
            return Color(red: 1.0, green: 0.68, blue: 0.20)
        default:
            return nil
        }
    }

    private var borderColor: Color {
        if isSelected {
            return .accentColor
        }
        if isLoadingAI {
            return Color(red: 0.62, green: 0.48, blue: 1.0).opacity(0.9)
        }
        switch flag {
        case .pick:
            return Color(red: 0.22, green: 0.85, blue: 0.48).opacity(0.75)
        case .reject:
            return Color(red: 1.0, green: 0.30, blue: 0.26).opacity(0.55)
        case .unflagged:
            return Color.white.opacity(0.14)
        }
    }

    private var tooltipText: String {
        if isLoadingAI {
            return "\(asset.displayName) — \(strings.aiCoachFilmstripAnalyzingTooltip)"
        }
        if hasAICritique {
            return "\(asset.displayName) — \(strings.aiCoachFilmstripAvailableTooltip)"
        }
        return asset.displayName
    }

    private var cellOpacity: Double {
        if isSelected {
            return flag == .reject ? 0.85 : 1.0
        }
        if isLoadingAI {
            return flag == .reject ? 0.9 : 1.0
        }
        return flag == .reject ? 0.42 : 0.78
    }

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(.white.opacity(0.08))

            if let thumbnail {
                Image(decorative: thumbnail, scale: 1.0, orientation: .up)
                    .resizable()
                    .scaledToFill()
                    .frame(width: 88, height: 60)
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            } else {
                Image(systemName: "photo")
                    .font(.system(size: 16))
                    .foregroundStyle(.white.opacity(0.28))
            }

            // Top indicators: left = severity dot, right = culling flag
            VStack {
                HStack(spacing: 0) {
                    if let dotColor = severityDotColor {
                        Circle()
                            .fill(dotColor)
                            .frame(width: 7.5, height: 7.5)
                            .overlay(Circle().strokeBorder(.black.opacity(0.6), lineWidth: 1))
                            .padding(5)
                    }

                    Spacer(minLength: 0)

                    if flag == .pick {
                        Image(systemName: "star.fill")
                            .font(.system(size: 8.5, weight: .bold))
                            .foregroundStyle(.white)
                            .padding(3.5)
                            .background(Color(red: 0.16, green: 0.72, blue: 0.38), in: Circle())
                            .padding(4)
                    } else if flag == .reject {
                        Image(systemName: "xmark")
                            .font(.system(size: 8.5, weight: .bold))
                            .foregroundStyle(.white)
                            .padding(3.5)
                            .background(Color(red: 0.90, green: 0.24, blue: 0.20), in: Circle())
                            .padding(4)
                    }
                }
                Spacer(minLength: 0)
            }

            if isEdited || hasAICritique || isLoadingAI || asset.isPairedRawAndJpeg || asset.primaryKind == .raw {
                VStack {
                    Spacer(minLength: 0)
                    HStack(spacing: 4) {
                        if isEdited || hasAICritique || isLoadingAI {
                            HStack(spacing: 3) {
                                if isEdited {
                                    Image(systemName: "crop.rotate")
                                        .font(.system(size: 8.5, weight: .bold))
                                        .foregroundStyle(.white)
                                        .padding(3)
                                        .background(Color.accentColor.opacity(0.9), in: Circle())
                                }
                                if isLoadingAI {
                                    HStack(spacing: 3) {
                                        AISpinnerRing(size: 8.5, lineWidth: 1.5, color: .white)
                                        Text("AI")
                                            .font(.system(size: 8, weight: .bold, design: .rounded))
                                            .foregroundStyle(.white)
                                    }
                                    .padding(.horizontal, 5)
                                    .padding(.vertical, 2.5)
                                    .background(
                                        LinearGradient(
                                            colors: [
                                                Color(red: 0.56, green: 0.38, blue: 0.98),
                                                Color(red: 0.32, green: 0.54, blue: 0.98)
                                            ],
                                            startPoint: .leading,
                                            endPoint: .trailing
                                        ),
                                        in: Capsule()
                                    )
                                    .overlay(
                                        Capsule().strokeBorder(.white.opacity(0.3), lineWidth: 0.75)
                                    )
                                    .shadow(color: .black.opacity(0.45), radius: 2, y: 1)
                                } else if hasAICritique {
                                    Image(systemName: "sparkles")
                                        .font(.system(size: 9, weight: .bold))
                                        .foregroundStyle(.white)
                                        .frame(width: 17, height: 17)
                                        .background(
                                            LinearGradient(
                                                colors: [
                                                    Color(red: 0.56, green: 0.38, blue: 0.98),
                                                    Color(red: 0.34, green: 0.54, blue: 0.98)
                                                ],
                                                startPoint: .topLeading,
                                                endPoint: .bottomTrailing
                                            ),
                                            in: Circle()
                                        )
                                        .overlay(
                                            Circle().strokeBorder(.white.opacity(0.35), lineWidth: 0.75)
                                        )
                                        .shadow(color: .black.opacity(0.45), radius: 2, y: 1)
                                }
                            }
                            .padding(4)
                        }
                        Spacer(minLength: 0)
                        if asset.isPairedRawAndJpeg || asset.primaryKind == .raw {
                            Text(asset.badgeLabel)
                                .font(.system(size: 8.5, weight: .semibold, design: .rounded))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 4)
                                .padding(.vertical, 1.5)
                                .background(.black.opacity(0.68), in: Capsule())
                                .padding(4)
                        }
                    }
                }
            }

            if isLoadingAI {
                TimelineView(.animation) { context in
                    let phase = context.date.timeIntervalSinceReferenceDate
                        .truncatingRemainder(dividingBy: 1.2) / 1.2
                    VStack(spacing: 0) {
                        Spacer(minLength: 0)
                        GeometryReader { geo in
                            let w = max(1, geo.size.width)
                            ZStack(alignment: .leading) {
                                Rectangle().fill(.black.opacity(0.45))
                                LinearGradient(
                                    colors: [
                                        Color(red: 0.56, green: 0.38, blue: 0.98),
                                        Color(red: 0.34, green: 0.62, blue: 1.0),
                                        Color(red: 0.56, green: 0.38, blue: 0.98)
                                    ],
                                    startPoint: .leading,
                                    endPoint: .trailing
                                )
                                .frame(width: w * 0.48)
                                .offset(x: -w * 0.48 + w * 1.48 * phase)
                            }
                        }
                        .frame(height: 2.5)
                    }
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                }
                .allowsHitTesting(false)
            }
        }
        .frame(width: 88, height: 60)
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .strokeBorder(borderColor, lineWidth: isSelected ? 2.5 : ((isLoadingAI || flag != .unflagged) ? 1.6 : 0.75))
        )
        .opacity(cellOpacity)
        .scaleEffect(isSelected ? 1.03 : 1.0)
        .animation(.easeOut(duration: 0.14), value: isSelected)
        .contentShape(Rectangle())
        .help(tooltipText)
        .task(id: "\(asset.id)#\(revision)") {
            thumbnail = await loadThumbnail()
        }
    }
}
