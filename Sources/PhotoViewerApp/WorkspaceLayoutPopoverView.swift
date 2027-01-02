import PhotoCoachCore
import SwiftUI

struct WorkspaceLayoutPopoverView: View {
    @Bindable var viewModel: ViewerViewModel

    var body: some View {
        let s = viewModel.strings

        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Image(systemName: "uiwindow.split.2x1")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Color.accentColor)
                Text(s.layoutPopoverTitle)
                    .font(.system(size: 13.5, weight: .semibold))
                Spacer(minLength: 0)
            }

            // Presets
            VStack(alignment: .leading, spacing: 6) {
                Text(s.layoutPresetsHeader)
                    .font(.system(size: 9.8, weight: .bold))
                    .tracking(0.5)
                    .foregroundStyle(.secondary)

                HStack(spacing: 6) {
                    ForEach(WorkspaceLayoutPreset.allCases, id: \.self) { preset in
                        let isActive = viewModel.workspaceLayout == WorkspaceLayoutConfig.preset(preset)
                        Button {
                            withAnimation(.easeOut(duration: 0.18)) {
                                viewModel.applyLayoutPreset(preset)
                            }
                        } label: {
                            Text(preset.localizedName(in: s.language))
                                .font(.system(size: 10.8, weight: isActive ? .semibold : .medium))
                                .lineLimit(1)
                                .minimumScaleFactor(0.8)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 5)
                                .background(
                                    isActive ? Color.accentColor.opacity(0.22) : Color.primary.opacity(0.07),
                                    in: RoundedRectangle(cornerRadius: 7, style: .continuous)
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                                        .strokeBorder(isActive ? Color.accentColor.opacity(0.6) : Color.clear, lineWidth: 1)
                                )
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            // Panel visibility toggles
            VStack(alignment: .leading, spacing: 6) {
                Text(s.layoutPanelsHeader)
                    .font(.system(size: 9.8, weight: .bold))
                    .tracking(0.5)
                    .foregroundStyle(.secondary)

                HStack(spacing: 6) {
                    LayoutPanelTogglePill(
                        systemName: "sidebar.left",
                        title: "\(s.layoutLeftPanelShort) (\(s.keys.c))",
                        isActive: viewModel.isEffectiveLeftSidebarVisible
                    ) {
                        withAnimation(.easeOut(duration: 0.18)) {
                            viewModel.toggleLeftSidebar()
                        }
                    }

                    LayoutPanelTogglePill(
                        systemName: "film",
                        title: "\(s.layoutFilmstripShort) (\(s.keys.t))",
                        isActive: viewModel.isFilmstripVisible
                    ) {
                        withAnimation(.easeOut(duration: 0.18)) {
                            viewModel.toggleFilmstrip()
                        }
                    }

                    LayoutPanelTogglePill(
                        systemName: "sidebar.right",
                        title: "\(s.layoutRightPanelShort) (\(s.keys.i))",
                        isActive: viewModel.isEffectiveRightSidebarVisible
                    ) {
                        withAnimation(.easeOut(duration: 0.18)) {
                            viewModel.toggleRightSidebar()
                        }
                    }
                }
            }

            Divider()

            // Widget list grouped by sidebar so Up/Down buttons match visual order
            VStack(alignment: .leading, spacing: 8) {
                Text(s.layoutWidgetsHeader)
                    .font(.system(size: 9.8, weight: .bold))
                    .tracking(0.5)
                    .foregroundStyle(.secondary)

                ForEach(PanelSide.allCases, id: \.self) { groupSide in
                    let sideWidgets = viewModel.workspaceLayout.widgets(for: groupSide)

                    VStack(alignment: .leading, spacing: 3) {
                        HStack(spacing: 5) {
                            Image(systemName: groupSide == .left ? "sidebar.left" : "sidebar.right")
                                .font(.system(size: 9.5, weight: .semibold))
                            Text(groupSide.localizedName(in: s.language).uppercased())
                                .font(.system(size: 9.2, weight: .bold))
                                .tracking(0.45)
                        }
                        .foregroundStyle(.secondary)
                        .padding(.top, 2)

                        if sideWidgets.isEmpty {
                            Text(s.layoutNoWidgetsOnSide)
                                .font(.system(size: 10.5))
                                .foregroundStyle(.tertiary)
                                .padding(.vertical, 3)
                                .padding(.leading, 4)
                        } else {
                            ForEach(sideWidgets) { placement in
                                let canUp = viewModel.workspaceLayout.canMoveUp(placement.id, visibleOnly: false)
                                let canDown = viewModel.workspaceLayout.canMoveDown(placement.id, visibleOnly: false)

                                HStack(spacing: 6) {
                                    Button {
                                        withAnimation(.easeOut(duration: 0.16)) {
                                            viewModel.toggleWidgetVisibility(placement.id)
                                        }
                                    } label: {
                                        Image(systemName: placement.isVisible ? "eye.fill" : "eye.slash")
                                            .font(.system(size: 11, weight: .medium))
                                            .foregroundStyle(placement.isVisible ? Color.accentColor : .secondary)
                                            .frame(width: 22, height: 22)
                                            .background(
                                                placement.isVisible ? Color.accentColor.opacity(0.14) : Color.primary.opacity(0.05),
                                                in: RoundedRectangle(cornerRadius: 6, style: .continuous)
                                            )
                                    }
                                    .buttonStyle(.plain)

                                    Image(systemName: placement.id.systemImage)
                                        .font(.system(size: 11))
                                        .foregroundStyle(placement.isVisible ? .primary : .secondary)
                                        .frame(width: 16)

                                    Text(placement.id.localizedTitle(in: s.language))
                                        .font(.system(size: 11.5, weight: .medium))
                                        .foregroundStyle(placement.isVisible ? .primary : .secondary)
                                        .lineLimit(1)

                                    Spacer(minLength: 4)

                                    HStack(spacing: 2) {
                                        ForEach(PanelSide.allCases, id: \.self) { side in
                                            let selected = placement.side == side
                                            Button {
                                                guard !selected else { return }
                                                withAnimation(.easeOut(duration: 0.18)) {
                                                    viewModel.moveWidget(placement.id, toSide: side, before: nil)
                                                }
                                            } label: {
                                                Text(side.shortLocalizedName(in: s.language))
                                                    .font(.system(size: 9.8, weight: selected ? .semibold : .medium))
                                                    .foregroundStyle(selected ? .white : .secondary)
                                                    .padding(.horizontal, 6)
                                                    .padding(.vertical, 2.5)
                                                    .background(
                                                        selected ? Color.accentColor : Color.clear,
                                                        in: RoundedRectangle(cornerRadius: 4, style: .continuous)
                                                    )
                                            }
                                            .buttonStyle(.plain)
                                        }
                                    }
                                    .padding(2)
                                    .background(Color.primary.opacity(0.07), in: RoundedRectangle(cornerRadius: 6, style: .continuous))

                                    HStack(spacing: 2) {
                                        Button {
                                            withAnimation(.easeOut(duration: 0.16)) {
                                                viewModel.moveWidgetUp(placement.id, visibleOnly: false)
                                            }
                                        } label: {
                                            Image(systemName: "chevron.up")
                                                .font(.system(size: 9.5, weight: .semibold))
                                                .frame(width: 18, height: 20)
                                        }
                                        .buttonStyle(.plain)
                                        .foregroundStyle(canUp ? .primary : .tertiary)
                                        .disabled(!canUp)
                                        .help(s.widgetMoveUpTitle)

                                        Button {
                                            withAnimation(.easeOut(duration: 0.16)) {
                                                viewModel.moveWidgetDown(placement.id, visibleOnly: false)
                                            }
                                        } label: {
                                            Image(systemName: "chevron.down")
                                                .font(.system(size: 9.5, weight: .semibold))
                                                .frame(width: 18, height: 20)
                                        }
                                        .buttonStyle(.plain)
                                        .foregroundStyle(canDown ? .primary : .tertiary)
                                        .disabled(!canDown)
                                        .help(s.widgetMoveDownTitle)
                                    }
                                }
                                .padding(.vertical, 2)
                            }
                        }
                    }
                }

                Text(s.layoutDragTip)
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 2)
            }

            Divider()

            HStack {
                Button(s.layoutResetDefault) {
                    withAnimation(.easeOut(duration: 0.18)) {
                        viewModel.resetWorkspaceLayout()
                    }
                }
                .buttonStyle(.bordered)
                .controlSize(.small)

                Spacer(minLength: 0)
            }
        }
        .padding(14)
        .frame(width: 344)
    }
}

private struct LayoutPanelTogglePill: View {
    let systemName: String
    let title: String
    let isActive: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 4) {
                Image(systemName: systemName)
                    .font(.system(size: 10.5))
                Text(title)
                    .font(.system(size: 10.4, weight: isActive ? .semibold : .medium))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .foregroundStyle(isActive ? Color.accentColor : .secondary)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 5)
            .background(
                isActive ? Color.accentColor.opacity(0.16) : Color.primary.opacity(0.06),
                in: RoundedRectangle(cornerRadius: 7, style: .continuous)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .strokeBorder(isActive ? Color.accentColor.opacity(0.45) : Color.clear, lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
    }
}
