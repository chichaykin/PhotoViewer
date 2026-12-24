import CoreGraphics
import PhotoCoachCore
import SwiftUI

struct FilmstripView: View {
    @Bindable var viewModel: ViewerViewModel

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(spacing: 8) {
                    ForEach(Array(viewModel.assets.enumerated()), id: \.element.id) { index, asset in
                        FilmstripThumbnailCell(
                            asset: asset,
                            isSelected: index == viewModel.selectedIndex,
                            loadThumbnail: {
                                await viewModel.thumbnail(for: asset)
                            }
                        )
                        .id(asset.id)
                        .onTapGesture {
                            viewModel.select(index: index)
                        }
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
            }
            .onChange(of: viewModel.selectedIndex) { _, newIndex in
                scrollToSelection(index: newIndex, proxy: proxy, animated: true)
            }
            .onAppear {
                scrollToSelection(index: viewModel.selectedIndex, proxy: proxy, animated: false)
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
    let loadThumbnail: () async -> CGImage?

    @State private var thumbnail: CGImage?

    var body: some View {
        ZStack(alignment: .bottomTrailing) {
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
