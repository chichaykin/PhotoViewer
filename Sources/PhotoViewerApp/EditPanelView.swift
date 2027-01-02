import AppKit
import PhotoCoachCore
import SwiftUI

struct EditPanelView: View {
    @Bindable var viewModel: ViewerViewModel

    var body: some View {
        let s = viewModel.strings

        ScrollView(.vertical, showsIndicators: false) {
            VStack(alignment: .leading, spacing: 14) {
                // Header
                HStack(spacing: 8) {
                    Text(s.editPanelTitle)
                        .font(.system(size: 10, weight: .bold))
                        .tracking(0.6)
                        .foregroundStyle(.white.opacity(0.65))

                    Spacer(minLength: 0)

                    Text(s.editNonDestructiveBadge)
                        .font(.system(size: 9.5, weight: .semibold, design: .rounded))
                        .foregroundStyle(Color(red: 0.35, green: 0.85, blue: 0.58))
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2.5)
                        .background(Color(red: 0.22, green: 0.82, blue: 0.48).opacity(0.16), in: Capsule())
                }

                Divider().overlay(.white.opacity(0.1))

                // 1. Straighten / Horizon
                EditSection(title: s.editSectionStraighten) {
                    HStack(spacing: 6) {
                        Button {
                            withAnimation(.easeOut(duration: 0.14)) {
                                viewModel.draftEdit.straightenDegrees = 0
                            }
                        } label: {
                            Text(String(format: "%+.1f°", viewModel.draftEdit.straightenDegrees))
                                .font(.system(size: 12, weight: .semibold, design: .monospaced))
                                .foregroundStyle(viewModel.draftEdit.hasStraighten ? Color.accentColor : .white.opacity(0.88))
                                .padding(.horizontal, 8)
                                .padding(.vertical, 4)
                                .background(
                                    viewModel.draftEdit.hasStraighten
                                        ? Color.accentColor.opacity(0.18)
                                        : Color.white.opacity(0.08),
                                    in: RoundedRectangle(cornerRadius: 6, style: .continuous)
                                )
                        }
                        .buttonStyle(.plain)
                        .help(s.editAngleResetHelp)

                        Button {
                            viewModel.draftEdit.straightenDegrees = ((viewModel.draftEdit.straightenDegrees - 0.5) * 10).rounded() / 10
                        } label: {
                            Text("−0.5°")
                                .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                                .foregroundStyle(.white.opacity(0.86))
                                .padding(.horizontal, 6)
                                .padding(.vertical, 4)
                                .background(.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                        }
                        .buttonStyle(.plain)
                        .help(s.editNudgeMinusHelp)

                        Button {
                            viewModel.draftEdit.straightenDegrees = ((viewModel.draftEdit.straightenDegrees + 0.5) * 10).rounded() / 10
                        } label: {
                            Text("+0.5°")
                                .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                                .foregroundStyle(.white.opacity(0.86))
                                .padding(.horizontal, 6)
                                .padding(.vertical, 4)
                                .background(.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                        }
                        .buttonStyle(.plain)
                        .help(s.editNudgePlusHelp)

                        Spacer(minLength: 0)
                    }

                    Slider(
                        value: Binding(
                            get: { viewModel.draftEdit.straightenDegrees },
                            set: { viewModel.draftEdit.straightenDegrees = ($0 * 10).rounded() / 10 }
                        ),
                        in: -PhotoEditParams.maxStraightenDegrees...PhotoEditParams.maxStraightenDegrees,
                        onEditingChanged: { editing in
                            viewModel.isDraggingStraighten = editing
                        }
                    )
                    .tint(.accentColor)

                    HStack {
                        Text("−45°")
                            .font(.system(size: 9.5, design: .monospaced))
                            .foregroundStyle(.white.opacity(0.45))
                        Spacer()
                        Text("0°")
                            .font(.system(size: 9.5, design: .monospaced))
                            .foregroundStyle(.white.opacity(0.45))
                        Spacer()
                        Text("+45°")
                            .font(.system(size: 9.5, design: .monospaced))
                            .foregroundStyle(.white.opacity(0.45))
                    }

                    let canAutoLevel = viewModel.autoVisionStraightenDegrees != nil
                    Button {
                        withAnimation(.easeOut(duration: 0.16)) {
                            viewModel.applyAutoHorizonFromVision()
                        }
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "level")
                                .font(.system(size: 11.5, weight: .semibold))
                            Text(s.editAutoVisionButton)
                                .font(.system(size: 11.5, weight: .semibold))
                            Spacer(minLength: 0)
                            if let angle = viewModel.autoVisionStraightenDegrees {
                                let flipSign: Double = (viewModel.draftEdit.flipHorizontal != viewModel.draftEdit.flipVertical) ? -1.0 : 1.0
                                Text(String(format: "%+.1f°", -angle * flipSign))
                                    .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                                    .foregroundStyle(.white.opacity(0.8))
                            }
                        }
                        .foregroundStyle(canAutoLevel ? Color(red: 1.0, green: 0.80, blue: 0.35) : .white.opacity(0.4))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 7)
                        .background(
                            canAutoLevel
                                ? Color(red: 1.0, green: 0.72, blue: 0.22).opacity(0.16)
                                : Color.white.opacity(0.05),
                            in: RoundedRectangle(cornerRadius: 8, style: .continuous)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .strokeBorder(
                                    canAutoLevel ? Color(red: 1.0, green: 0.72, blue: 0.22).opacity(0.35) : Color.white.opacity(0.08),
                                    lineWidth: 1
                                )
                        )
                    }
                    .buttonStyle(.plain)
                    .disabled(!canAutoLevel)
                    .help(canAutoLevel ? s.editAutoVisionHelp : s.editAutoVisionUnavailableHelp())
                }

                Divider().overlay(.white.opacity(0.1))

                // 2. Rotate & Flip
                EditSection(title: s.editSectionRotateFlip) {
                    HStack(spacing: 6) {
                        EditIconActionButton(
                            systemName: "rotate.left",
                            help: s.editRotateLeftHelp
                        ) {
                            withAnimation(.easeOut(duration: 0.14)) {
                                viewModel.rotateDraftLeft90()
                            }
                        }

                        EditIconActionButton(
                            systemName: "rotate.right",
                            help: s.editRotateRightHelp
                        ) {
                            withAnimation(.easeOut(duration: 0.14)) {
                                viewModel.rotateDraftRight90()
                            }
                        }

                        EditIconActionButton(
                            systemName: "arrow.left.and.right.righttriangle.left.righttriangle.right",
                            isActive: viewModel.draftEdit.flipHorizontal,
                            help: s.editFlipHorizontalHelp
                        ) {
                            withAnimation(.easeOut(duration: 0.14)) {
                                viewModel.flipDraftHorizontal()
                            }
                        }

                        EditIconActionButton(
                            systemName: "arrow.up.and.down.righttriangle.up.righttriangle.down",
                            isActive: viewModel.draftEdit.flipVertical,
                            help: s.editFlipVerticalHelp
                        ) {
                            withAnimation(.easeOut(duration: 0.14)) {
                                viewModel.flipDraftVertical()
                            }
                        }
                    }
                }

                Divider().overlay(.white.opacity(0.1))

                // 3. Crop Aspect Presets
                EditSection(title: s.editSectionCrop) {
                    LazyVGrid(
                        columns: [
                            GridItem(.flexible(), spacing: 6),
                            GridItem(.flexible(), spacing: 6),
                            GridItem(.flexible(), spacing: 6)
                        ],
                        spacing: 6
                    ) {
                        ForEach(CropAspectPreset.allCases, id: \.self) { preset in
                            let isSelected = viewModel.draftEdit.aspectPreset == preset
                            Button {
                                withAnimation(.easeOut(duration: 0.14)) {
                                    viewModel.selectDraftAspectPreset(preset)
                                }
                            } label: {
                                Text(preset.localizedName(in: s.language))
                                    .font(.system(size: 10.8, weight: isSelected ? .semibold : .medium))
                                    .foregroundStyle(isSelected ? .black : .white.opacity(0.84))
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 6)
                                    .background(
                                        isSelected ? Color.white : Color.white.opacity(0.08),
                                        in: RoundedRectangle(cornerRadius: 7, style: .continuous)
                                    )
                            }
                            .buttonStyle(.plain)
                            .help(s.editAspectPresetHelp(preset))
                        }
                    }

                    HStack(spacing: 8) {
                        Button {
                            withAnimation(.easeOut(duration: 0.14)) {
                                viewModel.swapDraftCropOrientation()
                            }
                        } label: {
                            HStack(spacing: 5) {
                                Image(systemName: "rectangle.portrait.rotate")
                                    .font(.system(size: 11))
                                Text(s.editSwapOrientationTitle)
                                    .font(.system(size: 11, weight: .medium))
                            }
                            .foregroundStyle(.white.opacity(0.88))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 6)
                            .background(.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                        }
                        .buttonStyle(.plain)
                        .disabled(viewModel.draftEdit.aspectPreset == .ratio1x1)
                        .help(s.editSwapOrientationHelp)
                    }

                    if let outputSize = viewModel.draftOutputDimensionsText {
                        HStack {
                            Text(s.editCropDimensionsLabel)
                                .font(.system(size: 11))
                                .foregroundStyle(.white.opacity(0.55))
                            Spacer()
                            Text(outputSize)
                                .font(.system(size: 11.5, weight: .semibold, design: .monospaced))
                                .foregroundStyle(.white.opacity(0.9))
                        }
                        .padding(.top, 2)
                    }
                }

                Divider().overlay(.white.opacity(0.1))

                // 4. Compare / Reset
                HStack(spacing: 8) {
                    Button {
                        viewModel.isPeekingOriginal.toggle()
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: viewModel.isPeekingOriginal ? "eye.fill" : "eye")
                                .font(.system(size: 11))
                            Text(viewModel.isPeekingOriginal ? s.editShowEditedTitle : s.editPeekOriginalTitle)
                                .font(.system(size: 11, weight: .medium))
                        }
                        .foregroundStyle(viewModel.isPeekingOriginal ? .black : .white.opacity(0.88))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                        .background(
                            viewModel.isPeekingOriginal ? Color.white : Color.white.opacity(0.08),
                            in: RoundedRectangle(cornerRadius: 7, style: .continuous)
                        )
                    }
                    .buttonStyle(.plain)
                    .help(s.peekOriginalButtonHelp)

                    Button {
                        withAnimation(.easeOut(duration: 0.14)) {
                            viewModel.resetDraftEdit()
                        }
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "arrow.counterclockwise")
                                .font(.system(size: 11))
                            Text(s.editResetButton)
                                .font(.system(size: 11, weight: .medium))
                        }
                        .foregroundStyle(viewModel.draftEdit.isIdentity ? .white.opacity(0.35) : .white.opacity(0.88))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                        .background(.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .disabled(viewModel.draftEdit.isIdentity)
                    .help(s.editResetHelp)
                }

                // 5. Save Copy Next to Original (hold Shift to Replace Original)
                let isShiftReplace = viewModel.isShiftKeyPressed
                let canReplace = viewModel.canOverwriteCurrentOriginal
                let isActionDisabled = viewModel.draftEdit.isIdentity
                    || viewModel.isExportingEdit
                    || (isShiftReplace && !canReplace)
                Button {
                    let liveShiftOnly = NSEvent.modifierFlags.intersection([.shift, .command, .control, .option]) == .shift
                    if isShiftReplace || liveShiftOnly {
                        viewModel.overwriteCurrentOriginal()
                    } else {
                        viewModel.exportCurrentEditedCopy()
                    }
                } label: {
                    HStack(spacing: 7) {
                        if viewModel.isExportingEdit {
                            ProgressView()
                                .controlSize(.small)
                                .tint(.white)
                            Text(viewModel.isReplacingOriginal ? s.editReplacingLabel : s.editExportingLabel)
                                .font(.system(size: 12, weight: .semibold))
                        } else if isShiftReplace {
                            Image(systemName: canReplace ? "arrow.triangle.2.circlepath" : "nosign")
                                .font(.system(size: 12, weight: .semibold))
                            Text(canReplace ? s.editReplaceOriginalButton : s.editReplaceUnsupportedButton)
                                .font(.system(size: 12, weight: .semibold))
                        } else {
                            Image(systemName: "square.and.arrow.down")
                                .font(.system(size: 12, weight: .semibold))
                            Text(s.editExportCopyButton)
                                .font(.system(size: 12, weight: .semibold))
                        }
                    }
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 9)
                    .background(
                        isActionDisabled
                            ? Color.white.opacity(0.1)
                            : ((isShiftReplace || viewModel.isReplacingOriginal)
                                ? Color(red: 0.88, green: 0.25, blue: 0.22)
                                : Color.accentColor),
                        in: RoundedRectangle(cornerRadius: 9, style: .continuous)
                    )
                }
                .buttonStyle(.plain)
                .disabled(isActionDisabled)
                .help(isShiftReplace ? (canReplace ? s.editReplaceOriginalHelp : s.editReplaceUnsupportedHelp) : s.editExportCopyHelp)

                // 6. Cancel / Done
                HStack(spacing: 8) {
                    Button {
                        withAnimation(.easeOut(duration: 0.16)) {
                            viewModel.exitEditMode(commit: false)
                        }
                    } label: {
                        Text(s.editCancelButton)
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(.white.opacity(0.85))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 8)
                            .background(.white.opacity(0.1), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .help(s.editCancelHelp)

                    Button {
                        withAnimation(.easeOut(duration: 0.16)) {
                            viewModel.exitEditMode(commit: true)
                        }
                    } label: {
                        Text(s.editDoneButton)
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(.black)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 8)
                            .background(Color.white, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .help(s.editDoneHelp)
                }
            }
            .padding(14)
        }
        .frame(width: 324)
        .frame(maxHeight: .infinity, alignment: .top)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(.white.opacity(0.14), lineWidth: 1)
        )
        .shadow(color: .black.opacity(0.45), radius: 18, y: 6)
    }
}

private struct EditSection<Content: View>: View {
    let title: String
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.system(size: 10, weight: .bold))
                .tracking(0.6)
                .foregroundStyle(.white.opacity(0.48))

            content
        }
    }
}

private struct EditIconActionButton: View {
    let systemName: String
    var isActive: Bool = false
    let help: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(isActive ? Color.accentColor : .white.opacity(0.88))
                .frame(maxWidth: .infinity)
                .frame(height: 34)
                .background(
                    isActive ? Color.accentColor.opacity(0.2) : Color.white.opacity(0.08),
                    in: RoundedRectangle(cornerRadius: 8, style: .continuous)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .strokeBorder(isActive ? Color.accentColor.opacity(0.4) : Color.white.opacity(0.08), lineWidth: 1)
                )
        }
        .buttonStyle(.plain)
        .help(help)
    }
}
