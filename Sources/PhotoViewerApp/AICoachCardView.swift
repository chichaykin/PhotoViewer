import MediaEngine
import PhotoCoachCore
import SwiftUI

struct AICoachCardView: View {
    @Bindable var viewModel: ViewerViewModel

    private static let aiAccent = Color(red: 0.62, green: 0.48, blue: 1.0)

    private static let timestampFormatterRU: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "ru_RU")
        formatter.dateStyle = .short
        formatter.timeStyle = .short
        return formatter
    }()

    private static let timestampFormatterEN: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US")
        formatter.dateStyle = .short
        formatter.timeStyle = .short
        return formatter
    }()

    private func formattedTimestamp(_ date: Date, for language: ResolvedLanguage) -> String {
        let formatter = language == .russian ? Self.timestampFormatterRU : Self.timestampFormatterEN
        return formatter.string(from: date)
    }

    var body: some View {
        let s = viewModel.strings

        VStack(alignment: .leading, spacing: 10) {
            // Header + settings gear
            HStack(spacing: 6) {
                HStack(spacing: 5) {
                    Image(systemName: "sparkles")
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(Self.aiAccent)
                    Text(s.aiCoachCardTitle)
                        .font(.system(size: 10, weight: .bold))
                        .tracking(0.6)
                        .foregroundStyle(.white.opacity(0.62))
                }

                Spacer(minLength: 0)

                Text(viewModel.aiCoachSettings.provider.shortName)
                    .font(.system(size: 9.5, weight: .medium, design: .rounded))
                    .foregroundStyle(.white.opacity(0.55))
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(.white.opacity(0.06), in: Capsule())

                Button {
                    viewModel.isShowingAISettingsPopover.toggle()
                } label: {
                    Image(systemName: "gearshape")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.white.opacity(0.75))
                        .frame(width: 22, height: 22)
                        .background(.white.opacity(0.08), in: Circle())
                }
                .buttonStyle(.plain)
                .help(s.aiCoachSettingsHelp)
                .popover(isPresented: $viewModel.isShowingAISettingsPopover, arrowEdge: .leading) {
                    AICoachSettingsPopoverView(viewModel: viewModel)
                }
            }

            // Action / Loading / Critique body
            if viewModel.isLoadingAICoach {
                HStack(spacing: 8) {
                    ProgressView()
                        .controlSize(.small)
                        .tint(Self.aiAccent)
                    Text(s.aiCoachAnalyzingText)
                        .font(.system(size: 11.2))
                        .foregroundStyle(.white.opacity(0.84))
                    Spacer(minLength: 0)
                    Button(s.aiCoachCancelButton) {
                        viewModel.cancelAICoachRequest()
                    }
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.78))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(.white.opacity(0.1), in: Capsule())
                    .buttonStyle(.plain)
                    .help(s.aiCoachCancelHelp)
                }
                .padding(.vertical, 4)
            } else if let critique = viewModel.currentAICritique {
                critiqueContent(critique, strings: s)
            } else {
                VStack(alignment: .leading, spacing: 7) {
                    Button {
                        viewModel.requestAICoachCritique()
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "sparkles")
                                .font(.system(size: 11.5, weight: .semibold))
                            Text(s.aiCoachAskButton)
                                .font(.system(size: 11.8, weight: .semibold))
                            Spacer(minLength: 0)
                            Image(systemName: "chevron.right")
                                .font(.system(size: 10, weight: .semibold))
                                .opacity(0.7)
                        }
                        .foregroundStyle(.white)
                        .padding(.horizontal, 11)
                        .padding(.vertical, 8)
                        .background(
                            LinearGradient(
                                colors: [
                                    Color(red: 0.45, green: 0.34, blue: 0.92),
                                    Color(red: 0.30, green: 0.48, blue: 0.96)
                                ],
                                startPoint: .leading,
                                endPoint: .trailing
                            ),
                            in: RoundedRectangle(cornerRadius: 9, style: .continuous)
                        )
                    }
                    .buttonStyle(.plain)
                    .disabled(viewModel.displayedImage == nil)
                    .help(s.aiCoachAskButtonHelp)

                    Text(s.aiCoachIdleHint)
                        .font(.system(size: 10.2))
                        .foregroundStyle(.white.opacity(0.5))
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            if let errorMessage = viewModel.aiCoachErrorMessage {
                HStack(alignment: .top, spacing: 6) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.system(size: 10.5))
                        .foregroundStyle(Color(red: 1.0, green: 0.68, blue: 0.22))
                        .padding(.top, 1)
                    Text(errorMessage)
                        .font(.system(size: 10.5))
                        .foregroundStyle(.white.opacity(0.86))
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(8)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color(red: 1.0, green: 0.68, blue: 0.22).opacity(0.14), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Self.aiAccent.opacity(0.08), in: RoundedRectangle(cornerRadius: 11, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .strokeBorder(Self.aiAccent.opacity(0.26), lineWidth: 1)
        )
    }

    @ViewBuilder
    private func critiqueContent(_ critique: AICoachCritique, strings s: AppStrings) -> some View {
        VStack(alignment: .leading, spacing: 9) {
            // Headline + refresh
            HStack(alignment: .top, spacing: 6) {
                Text(critique.headline)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.white)
                    .fixedSize(horizontal: false, vertical: true)

                Spacer(minLength: 4)

                Button {
                    viewModel.requestAICoachCritique(forceRefresh: true)
                } label: {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.75))
                        .frame(width: 22, height: 22)
                        .background(.white.opacity(0.08), in: Circle())
                }
                .buttonStyle(.plain)
                .help(s.aiCoachRefreshHelp)
            }

            // Strengths
            if !critique.strengths.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    Text(s.aiCoachStrengthsHeader)
                        .font(.system(size: 9.8, weight: .bold))
                        .foregroundStyle(Color(red: 0.32, green: 0.88, blue: 0.56))
                    ForEach(Array(critique.strengths.enumerated()), id: \.offset) { _, item in
                        HStack(alignment: .top, spacing: 5) {
                            Image(systemName: "checkmark.circle.fill")
                                .font(.system(size: 9.5))
                                .foregroundStyle(Color(red: 0.32, green: 0.88, blue: 0.56))
                                .padding(.top, 2)
                            Text(item)
                                .font(.system(size: 11))
                                .foregroundStyle(.white.opacity(0.84))
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
            }

            // Improvements
            if !critique.improvements.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    Text(s.aiCoachImprovementsHeader)
                        .font(.system(size: 9.8, weight: .bold))
                        .foregroundStyle(Color(red: 1.0, green: 0.74, blue: 0.28))
                    ForEach(Array(critique.improvements.enumerated()), id: \.offset) { _, item in
                        HStack(alignment: .top, spacing: 5) {
                            Image(systemName: "sparkle")
                                .font(.system(size: 9.5))
                                .foregroundStyle(Color(red: 1.0, green: 0.74, blue: 0.28))
                                .padding(.top, 2)
                            Text(item)
                                .font(.system(size: 11))
                                .foregroundStyle(.white.opacity(0.84))
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
            }

            // Next time tip
            if !critique.nextTimeTip.isEmpty {
                HStack(alignment: .top, spacing: 6) {
                    Image(systemName: "camera.fill")
                        .font(.system(size: 10))
                        .foregroundStyle(Self.aiAccent)
                        .padding(.top, 2)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(s.aiCoachNextTimeHeader)
                            .font(.system(size: 9.6, weight: .bold))
                            .foregroundStyle(.white.opacity(0.58))
                        Text(critique.nextTimeTip)
                            .font(.system(size: 10.8))
                            .foregroundStyle(.white.opacity(0.88))
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .padding(8)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(.black.opacity(0.24), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            }

            // Suggested crop
            if let crop = critique.suggestedCrop {
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 5) {
                        Image(systemName: "crop")
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundStyle(Self.aiAccent)
                        Text(s.aiCoachSuggestedCropHeader)
                            .font(.system(size: 10, weight: .bold))
                            .foregroundStyle(.white.opacity(0.88))
                        if let aspect = crop.aspectLabel, !aspect.isEmpty {
                            Text(aspect)
                                .font(.system(size: 9.2, weight: .bold, design: .monospaced))
                                .foregroundStyle(.white.opacity(0.85))
                                .padding(.horizontal, 5)
                                .padding(.vertical, 1.5)
                                .background(Self.aiAccent.opacity(0.28), in: Capsule())
                        }
                    }

                    if !crop.rationale.isEmpty {
                        Text(crop.rationale)
                            .font(.system(size: 10.6))
                            .foregroundStyle(.white.opacity(0.76))
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    HStack(spacing: 6) {
                        Button {
                            withAnimation(.easeOut(duration: 0.16)) {
                                viewModel.isPreviewingAICrop.toggle()
                            }
                        } label: {
                            HStack(spacing: 4) {
                                Image(systemName: viewModel.isPreviewingAICrop ? "eye.fill" : "eye")
                                    .font(.system(size: 10))
                                Text(s.aiCoachPreviewCropTitle(isPreviewing: viewModel.isPreviewingAICrop))
                                    .font(.system(size: 10.4, weight: .semibold))
                            }
                            .foregroundStyle(viewModel.isPreviewingAICrop ? .black : .white.opacity(0.9))
                            .padding(.horizontal, 9)
                            .padding(.vertical, 5)
                            .background(
                                viewModel.isPreviewingAICrop ? Color.white : Color.white.opacity(0.1),
                                in: Capsule()
                            )
                        }
                        .buttonStyle(.plain)
                        .help(s.aiCoachPreviewCropHelp)

                        Button {
                            withAnimation(.easeOut(duration: 0.18)) {
                                viewModel.applyAISuggestedCrop()
                            }
                        } label: {
                            HStack(spacing: 4) {
                                Image(systemName: "crop.rotate")
                                    .font(.system(size: 10))
                                Text(s.aiCoachApplyCropTitle)
                                    .font(.system(size: 10.4, weight: .semibold))
                            }
                            .foregroundStyle(.white)
                            .padding(.horizontal, 9)
                            .padding(.vertical, 5)
                            .background(Self.aiAccent, in: Capsule())
                        }
                        .buttonStyle(.plain)
                        .help(s.aiCoachApplyCropHelp)
                    }
                }
                .padding(8)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(.black.opacity(0.28), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .strokeBorder(Self.aiAccent.opacity(0.28), lineWidth: 1)
                )
            }

            Text("\(critique.providerDisplayName) · \(formattedTimestamp(critique.createdAt, for: s.language))")
                .font(.system(size: 9.2, design: .monospaced))
                .foregroundStyle(.white.opacity(0.4))
                .frame(maxWidth: .infinity, alignment: .trailing)
        }
    }
}

private struct AICoachSettingsPopoverView: View {
    @Bindable var viewModel: ViewerViewModel

    @State private var draftSettings: AICoachSettings = AICoachSettings()
    @State private var draftCredentials: AICoachCredentials = AICoachCredentials()
    @State private var fetchedGeminiModels: [String] = []
    @State private var fetchedOpenAIModels: [String] = []
    @State private var isFetchingModels: Bool = false
    @State private var fetchModelsError: String?

    private var activeFetchedModels: [String] {
        draftSettings.provider == .gemini ? fetchedGeminiModels : fetchedOpenAIModels
    }

    private var activeRecommendedPresets: [String] {
        draftSettings.provider == .gemini
            ? AICoachSettings.geminiModelPresets
            : AICoachSettings.ollamaModelPresets
    }

    private var activeChipModels: [String] {
        if !activeFetchedModels.isEmpty {
            return Array(activeFetchedModels.prefix(6))
        }
        return activeRecommendedPresets
    }

    private var activeModelBinding: Binding<String> {
        Binding(
            get: {
                draftSettings.provider == .gemini ? draftSettings.geminiModel : draftSettings.openAIModel
            },
            set: { newValue in
                if draftSettings.provider == .gemini {
                    draftSettings.geminiModel = newValue
                } else {
                    draftSettings.openAIModel = newValue
                }
            }
        )
    }

    var body: some View {
        let s = viewModel.strings

        VStack(alignment: .leading, spacing: 12) {
            Text(s.aiCoachSettingsTitle)
                .font(.system(size: 13.5, weight: .semibold))

            VStack(alignment: .leading, spacing: 5) {
                Text(s.aiCoachProviderTitle)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.secondary)

                Picker(s.aiCoachProviderTitle, selection: $draftSettings.provider) {
                    ForEach(AICoachProvider.allCases, id: \.self) { provider in
                        Text(provider.shortName).tag(provider)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .onChange(of: draftSettings.provider) { _, _ in
                    fetchModelsError = nil
                    if activeFetchedModels.isEmpty {
                        fetchModels(silent: true)
                    }
                }
            }

            if draftSettings.provider == .gemini {
                VStack(alignment: .leading, spacing: 5) {
                    Text(s.aiCoachAPIKeyTitle)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.secondary)

                    SecureField("AIza...", text: $draftCredentials.geminiAPIKey)
                        .textFieldStyle(.roundedBorder)

                    if AICoachCredentialsStore.isUsingEnvironmentGeminiKey(credentials: draftCredentials) {
                        Label(s.aiCoachUsingEnvKeyBadge, systemImage: "checkmark.circle.fill")
                            .font(.system(size: 10))
                            .foregroundStyle(.green)
                    }

                    Text(s.aiCoachKeyStorageNote)
                        .font(.system(size: 9.8))
                        .foregroundStyle(.secondary)
                }
            } else {
                VStack(alignment: .leading, spacing: 5) {
                    Text(s.aiCoachBaseURLTitle)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.secondary)

                    TextField(AICoachSettings.defaultOpenAIBaseURL, text: $draftSettings.openAIBaseURL)
                        .textFieldStyle(.roundedBorder)
                }
            }

            // Shared Model selector with live refresh & dropdown menu
            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 6) {
                    Text(s.aiCoachModelTitle)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.secondary)

                    Spacer(minLength: 4)

                    if !activeFetchedModels.isEmpty {
                        Text(s.aiCoachModelsFetchedCount(activeFetchedModels.count))
                            .font(.system(size: 9.5, weight: .medium))
                            .foregroundStyle(.green)
                    }

                    Button {
                        fetchModels(silent: false)
                    } label: {
                        if isFetchingModels {
                            ProgressView()
                                .controlSize(.mini)
                                .frame(width: 16, height: 16)
                        } else {
                            Image(systemName: "arrow.clockwise")
                                .font(.system(size: 10.5, weight: .semibold))
                                .frame(width: 18, height: 18)
                        }
                    }
                    .buttonStyle(.borderless)
                    .disabled(isFetchingModels)
                    .help(s.aiCoachRefreshModelsHelp)
                }

                HStack(spacing: 4) {
                    TextField(
                        draftSettings.provider == .gemini
                            ? AICoachSettings.defaultGeminiModel
                            : AICoachSettings.defaultOpenAIModel,
                        text: activeModelBinding
                    )
                    .textFieldStyle(.roundedBorder)

                    Menu {
                        if !activeFetchedModels.isEmpty {
                            Section(s.aiCoachServerModelsLabel) {
                                ForEach(activeFetchedModels, id: \.self) { model in
                                    Button {
                                        activeModelBinding.wrappedValue = model
                                    } label: {
                                        if activeModelBinding.wrappedValue == model {
                                            Label(model, systemImage: "checkmark")
                                        } else {
                                            Text(model)
                                        }
                                    }
                                }
                            }
                        }

                        Section(s.aiCoachRecommendedPresetsLabel) {
                            ForEach(activeRecommendedPresets, id: \.self) { preset in
                                Button {
                                    activeModelBinding.wrappedValue = preset
                                } label: {
                                    if activeModelBinding.wrappedValue == preset {
                                        Label(preset, systemImage: "checkmark")
                                    } else {
                                        Text(preset)
                                    }
                                }
                            }
                        }
                    } label: {
                        Image(systemName: "chevron.up.chevron.down")
                            .font(.system(size: 10, weight: .semibold))
                            .frame(width: 24, height: 22)
                    }
                    .menuStyle(.borderedButton)
                    .menuIndicator(.hidden)
                    .fixedSize()
                    .help(s.aiCoachSelectModelMenuHelp)
                }

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 5) {
                        ForEach(activeChipModels, id: \.self) { preset in
                            Button(preset) {
                                activeModelBinding.wrappedValue = preset
                            }
                            .font(.system(size: 9.8, weight: .medium, design: .monospaced))
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                            .help(preset)
                        }
                    }
                }

                if let fetchModelsError {
                    Text(fetchModelsError)
                        .font(.system(size: 9.8))
                        .foregroundStyle(.orange)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            if draftSettings.provider == .openAICompatible {
                VStack(alignment: .leading, spacing: 5) {
                    Text(s.aiCoachAPIKeyOptionalTitle)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.secondary)

                    SecureField("sk-... (optional)", text: $draftCredentials.openAIAPIKey)
                        .textFieldStyle(.roundedBorder)
                }
            }

            Divider()

            HStack {
                Button(s.aiCoachSaveButton) {
                    viewModel.updateAICoachSettings(draftSettings, credentials: draftCredentials)
                    viewModel.isShowingAISettingsPopover = false
                }
                .buttonStyle(.bordered)
                .help(s.aiCoachSaveHelp)

                Spacer(minLength: 8)

                Button(s.aiCoachSaveAndRunButton) {
                    viewModel.updateAICoachSettings(draftSettings, credentials: draftCredentials)
                    viewModel.isShowingAISettingsPopover = false
                    viewModel.requestAICoachCritique(forceRefresh: true)
                }
                .buttonStyle(.borderedProminent)
                .disabled(viewModel.displayedImage == nil)
                .help(s.aiCoachSaveAndRunHelp)
            }
        }
        .padding(14)
        .frame(width: 340)
        .onAppear {
            draftSettings = viewModel.aiCoachSettings
            draftCredentials = viewModel.aiCredentials
            fetchModels(silent: true)
        }
    }

    private func fetchModels(silent: Bool) {
        let provider = draftSettings.provider
        if silent && provider == .gemini
            && AICoachCredentialsStore.effectiveGeminiAPIKey(credentials: draftCredentials) == nil {
            return
        }

        let settingsSnapshot = draftSettings
        let credentialsSnapshot = draftCredentials
        isFetchingModels = true
        if !silent {
            fetchModelsError = nil
        }

        Task {
            do {
                let models = try await AICoachService.fetchAvailableModels(
                    settings: settingsSnapshot,
                    credentials: credentialsSnapshot
                )
                isFetchingModels = false
                if provider == .gemini {
                    fetchedGeminiModels = models
                } else {
                    fetchedOpenAIModels = models
                }
                if !silent {
                    fetchModelsError = nil
                }
            } catch {
                isFetchingModels = false
                if !silent {
                    fetchModelsError = error.localizedDescription
                }
            }
        }
    }
}
