import CoreGraphics
import PhotoCoachCore
import SwiftUI

struct FilmstripView: View {
    @Bindable var viewModel: ViewerViewModel

    var body: some View {
        HStack(spacing: 0) {
            // Left quick filter & summary controls
            VStack(spacing: 6) {
                Button {
                    withAnimation(.easeOut(duration: 0.16)) {
                        viewModel.showOnlyIssuesInFilmstrip.toggle()
                    }
                } label: {
                    let count = viewModel.folderIssueCount
                    HStack(spacing: 4) {
                        Image(systemName: viewModel.showOnlyIssuesInFilmstrip ? "exclamationmark.triangle.fill" : "line.3.horizontal.decrease.circle")
                            .font(.system(size: 10.5))
                        Text(viewModel.showOnlyIssuesInFilmstrip ? "⚠ \(count)" : "Все")
                            .font(.system(size: 10.5, weight: .semibold))
                    }
                    .foregroundStyle(viewModel.showOnlyIssuesInFilmstrip ? Color.black : Color.white.opacity(0.88))
                    .frame(width: 68, height: 24)
                    .background(
                        viewModel.showOnlyIssuesInFilmstrip ? Color.orange : Color.white.opacity(0.1),
                        in: RoundedRectangle(cornerRadius: 6, style: .continuous)
                    )
                }
                .buttonStyle(.plain)
                .help("Показать все кадры или только с ошибками")

                Button {
                    viewModel.isSessionSummaryPresented = true
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "chart.bar.doc.horizontal")
                            .font(.system(size: 10.5))
                        Text("Итоги")
                            .font(.system(size: 10.5, weight: .semibold))
                    }
                    .foregroundStyle(.white.opacity(0.88))
                    .frame(width: 68, height: 24)
                    .background(.white.opacity(0.1), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                }
                .buttonStyle(.plain)
                .help("Открыть сводку «Итоги съёмки»")
            }
            .padding(.leading, 10)
            .padding(.trailing, 4)

            Divider()
                .overlay(.white.opacity(0.1))
                .padding(.vertical, 12)

            ScrollViewReader { proxy in
                ScrollView(.horizontal, showsIndicators: false) {
                    let items = viewModel.filteredFilmstripItems
                    if items.isEmpty {
                        Text("Кадры с ошибками не найдены")
                            .font(.system(size: 12))
                            .foregroundStyle(.white.opacity(0.55))
                            .padding(.horizontal, 16)
                            .frame(height: 60)
                    } else {
                        LazyHStack(spacing: 8) {
                            ForEach(items, id: \.asset.id) { item in
                                FilmstripThumbnailCell(
                                    asset: item.asset,
                                    isSelected: item.index == viewModel.selectedIndex,
                                    severity: viewModel.folderSeverities[item.asset.id],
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
                        .padding(.vertical, 8)
                    }
                }
                .onChange(of: viewModel.selectedIndex) { _, newIndex in
                    scrollToSelection(index: newIndex, proxy: proxy, animated: true)
                }
                .onAppear {
                    scrollToSelection(index: viewModel.selectedIndex, proxy: proxy, animated: false)
                }
            }
        }
        .frame(height: 78)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(.white.opacity(0.14), lineWidth: 1)
        )
        .shadow(color: .black.opacity(0.45), radius: 18, y: 6)
        .padding(.horizontal, 18)
        .padding(.bottom, 14)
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

private struct FilmstripThumbnailCell: View {
    let asset: PhotoAsset
    let isSelected: Bool
    let severity: FindingSeverity?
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

            if let dotColor = severityDotColor {
                VStack {
                    HStack {
                        Circle()
                            .fill(dotColor)
                            .frame(width: 7.5, height: 7.5)
                            .overlay(Circle().strokeBorder(.black.opacity(0.6), lineWidth: 1))
                            .padding(5)
                        Spacer(minLength: 0)
                    }
                    Spacer(minLength: 0)
                }
            }

            if asset.isPairedRawAndJpeg || asset.primaryKind == .raw {
                VStack {
                    Spacer(minLength: 0)
                    HStack {
                        Spacer(minLength: 0)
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
        .frame(width: 88, height: 60)
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .strokeBorder(
                    isSelected ? Color.accentColor : Color.white.opacity(0.14),
                    lineWidth: isSelected ? 2.5 : 0.75
                )
        )
        .opacity(isSelected ? 1.0 : 0.76)
        .scaleEffect(isSelected ? 1.03 : 1.0)
        .animation(.easeOut(duration: 0.14), value: isSelected)
        .contentShape(Rectangle())
        .help(asset.displayName)
        .task(id: asset.id) {
            thumbnail = await loadThumbnail()
        }
    }
}
