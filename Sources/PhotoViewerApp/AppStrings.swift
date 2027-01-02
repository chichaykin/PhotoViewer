import Foundation
import PhotoCoachCore

struct AppStrings: Sendable {
    let language: ResolvedLanguage
    let keys: KeyboardShortcutLabels

    func t(_ ru: String, _ en: String) -> String {
        language == .russian ? ru : en
    }

    // MARK: - General / Zoom
    var fitZoomLabel: String { t("Вписано", "Fit") }
    var scanningFolders: String { t("Сканирование папок…", "Scanning folders…") }
    var revealInFinder: String { t("Показать в Finder", "Reveal in Finder") }
    var revealInFinderHelp: String {
        t("Открыть папку Selected в Finder", "Reveal the Selected folder in Finder")
    }
    var languageButtonHelp: String {
        t("Язык интерфейса и подсказок (Русский / English / Системный)", "Interface and tooltip language (System / Русский / English)")
    }
    var languageMenuTitle: String { t("Язык", "Language") }

    // MARK: - Top HUD Tooltips
    func pickButtonHelp(isPicked: Bool) -> String {
        if isPicked {
            return t("Снять метку «Лучшее» (\(keys.p))", "Remove Pick flag (\(keys.p))")
        }
        return t("Отметить как «Лучшее» (\(keys.p))", "Flag as Pick (\(keys.p))")
    }

    func rejectButtonHelp(isRejected: Bool) -> String {
        if isRejected {
            return t("Снять метку «Брак» (\(keys.x))", "Remove Reject flag (\(keys.x))")
        }
        return t("Отметить как «Брак» (\(keys.x))", "Flag as Reject (\(keys.x))")
    }

    var zoomButtonHelp: String {
        t("Переключить Вписано ↔ 100% (\(keys.z) или двойной клик)", "Toggle Fit ↔ 100% (\(keys.z) or double-click)")
    }
    var openButtonHelp: String {
        t("Открыть фото или папку (⌘O)", "Open a photo or folder (⌘O)")
    }
    var faceZoomButtonHelp: String {
        t("Зум 100% на лицо или главный объект (\(keys.f))", "Zoom 100% to face or main subject (\(keys.f))")
    }
    func visionOverlayHelp(isVisible: Bool) -> String {
        if isVisible {
            return t("Скрыть рамки резкости и горизонт (\(keys.v))", "Hide sharpness boxes and horizon (\(keys.v))")
        }
        return t("Показать рамки резкости и горизонт Vision (\(keys.v))", "Show Vision sharpness boxes and horizon (\(keys.v))")
    }
    func zebraOverlayHelp(isVisible: Bool) -> String {
        if isVisible {
            return t("Скрыть подсветку пересветов и теней (\(keys.j))", "Hide clipping zebra overlay (\(keys.j))")
        }
        return t("Подсветка пересветов и теней («зебра», \(keys.j))", "Highlight & shadow clipping zebra (\(keys.j))")
    }
    func gridOverlayHelp(isVisible: Bool) -> String {
        if isVisible {
            return t("Скрыть сетку третей (\(keys.g))", "Hide rule-of-thirds grid (\(keys.g))")
        }
        return t("Показать сетку третей (\(keys.g))", "Show rule-of-thirds grid (\(keys.g))")
    }
    func leftSidebarHelp(isVisible: Bool) -> String {
        if isVisible {
            return t("Скрыть левую панель разбора (\(keys.c))", "Hide analysis sidebar (\(keys.c))")
        }
        return t("Показать левую панель разбора (\(keys.c))", "Show analysis sidebar (\(keys.c))")
    }
    func inspectorHelp(isVisible: Bool) -> String {
        if isVisible {
            return t("Скрыть правый инспектор EXIF и гистограмму (\(keys.i))", "Hide right EXIF & histogram inspector (\(keys.i))")
        }
        return t("Показать правый инспектор EXIF и гистограмму (\(keys.i))", "Show right EXIF & histogram inspector (\(keys.i))")
    }
    var layoutPopoverButtonHelp: String {
        t("Настройка панелей и блоков: показать/скрыть, порядок и перенос между сторонами", "Customize panels & widgets: show/hide, reorder, and move between sides")
    }
    var moreMenuHelp: String {
        t("Дополнительно: итоги съёмки, чистый экран, полный экран, язык", "More: session summary, clean mode, fullscreen, language")
    }
    var layoutPopoverTitle: String { t("Панели и элементы", "Panels & Widgets") }
    var layoutPresetsHeader: String { t("ПРЕСЕТЫ РАСКЛАДКИ", "LAYOUT PRESETS") }
    var layoutPanelsHeader: String { t("ПАНЕЛИ", "PANELS") }
    var layoutWidgetsHeader: String { t("БЛОКИ И ПОРЯДОК", "WIDGETS & ORDER") }
    var layoutLeftPanelShort: String { t("Левая", "Left") }
    var layoutRightPanelShort: String { t("Правая", "Right") }
    var layoutFilmstripShort: String { t("Лента", "Filmstrip") }
    var layoutResetDefault: String { t("Сбросить по умолчанию", "Reset to Default") }
    var layoutDragTip: String {
        t("Перетаскивайте блоки за заголовок прямо в панелях или между сторонами окна.", "Drag any widget header to reorder it or move it to the opposite panel.")
    }
    func layoutEmptySideToast(_ side: PanelSide) -> String {
        side == .left
            ? t("В левой панели пока нет блоков — выберите или перетащите их", "No widgets are assigned to the left panel — enable or drag one there")
            : t("В правой панели пока нет блоков — выберите или перетащите их", "No widgets are assigned to the right panel — enable or drag one there")
    }
    func widgetCollapseHelp(isCollapsed: Bool) -> String {
        isCollapsed ? t("Развернуть блок", "Expand widget") : t("Свернуть блок", "Collapse widget")
    }
    func widgetCollapseActionTitle(isCollapsed: Bool) -> String {
        isCollapsed ? t("Развернуть", "Expand") : t("Свернуть", "Collapse")
    }
    var layoutNoWidgetsOnSide: String {
        t("Нет блоков на этой стороне", "No widgets on this side")
    }
    func widgetDragHelp() -> String {
        t("Перетащите за заголовок, чтобы поменять порядок или перенести на другую сторону", "Drag header to reorder or move to the opposite panel")
    }
    func widgetMoveToSideTitle(_ side: PanelSide) -> String {
        side == .left ? t("Перенести влево", "Move to Left Panel") : t("Перенести вправо", "Move to Right Panel")
    }
    var widgetMoveUpTitle: String { t("Переместить выше", "Move Up") }
    var widgetMoveDownTitle: String { t("Переместить ниже", "Move Down") }
    var widgetHideTitle: String { t("Скрыть блок", "Hide Widget") }
    var widgetActionsHelp: String { t("Действия с блоком: перенос, порядок, скрытие", "Widget actions: move, reorder, hide") }
    func dropZoneLabel(for side: PanelSide) -> String {
        side == .left ? t("Перетащите блок в левую панель", "Drop into Left Panel") : t("Перетащите блок в правую панель", "Drop into Right Panel")
    }
    var dropZoneAppendLabel: String {
        t("Поместить в конец панели", "Drop at bottom of panel")
    }
    func filmstripHelp(isVisible: Bool) -> String {
        if isVisible {
            return t("Скрыть ленту миниатюр (\(keys.t))", "Hide filmstrip (\(keys.t))")
        }
        return t("Показать ленту миниатюр (\(keys.t))", "Show filmstrip (\(keys.t))")
    }
    var sessionSummaryHelp: String {
        t("Открыть сводку «Итоги съёмки» по папке (⌘⇧S)", "Open folder Session Summary (⌘⇧S)")
    }
    var cleanModeHelp: String {
        t("Чистый экран — скрыть панели (Tab)", "Clean mode — hide panels (Tab)")
    }
    var fullscreenHelp: String {
        t("Переключить полноэкранный режим (⌘⌃F)", "Toggle fullscreen mode (⌘⌃F)")
    }

    func coachStatusLabel(for report: PhotoCoachReport) -> String {
        let count = report.actionableFindingsCount
        if count == 0 { return t("ОК", "OK") }
        if language == .english {
            return count == 1 ? "1 tip" : "\(count) tips"
        }
        let mod100 = abs(count) % 100
        let mod10 = abs(count) % 10
        let noun: String
        if (11...14).contains(mod100) {
            noun = "советов"
        } else if mod10 == 1 {
            noun = "совет"
        } else if (2...4).contains(mod10) {
            noun = "совета"
        } else {
            noun = "советов"
        }
        return "\(count) \(noun)"
    }

    func coachStatusHelp(for report: PhotoCoachReport) -> String {
        let base = language == .russian ? report.summaryHeadline : englishSummaryHeadline(for: report)
        return "\(base) — \(t("открыть фото-тренер", "open Photo Coach"))"
    }

    private func englishSummaryHeadline(for report: PhotoCoachReport) -> String {
        let count = report.actionableFindingsCount
        if count == 0 { return "No major exposure issues found" }
        return report.overallSeverity == .critical ? "Critical issues found (\(count))" : "Recommendations available (\(count))"
    }

    // MARK: - Filmstrip
    func filterPillTitle(_ filter: FilmstripFilter) -> String {
        switch filter {
        case .all:
            return t("Все", "All")
        case .picks:
            return t("★ Лучшее", "★ Picks")
        case .issues:
            return t("⚠ Ошибки", "⚠ Issues")
        case .rejects:
            return t("✕ Брак", "✕ Rejects")
        }
    }

    func filterPillHelp(_ filter: FilmstripFilter) -> String {
        switch filter {
        case .all:
            return t("Показать все кадры папки", "Show all photos in folder")
        case .picks:
            return t("Показать только кадры с меткой «Лучшее» (\(keys.p))", "Show only Pick-flagged photos (\(keys.p))")
        case .issues:
            return t("Показать только кадры с ошибками съёмки", "Show only photos with shooting issues")
        case .rejects:
            return t("Показать только кадры с меткой «Брак» (\(keys.x))", "Show only Reject-flagged photos (\(keys.x))")
        }
    }

    func exportSelectedTitle(_ count: Int) -> String {
        t("В Selected/ (\(count))", "To Selected/ (\(count))")
    }
    var exportSelectedHelp: String {
        t("Скопировать лучшие кадры в подпапку Selected/ (⌘E)", "Copy picked photos to the Selected/ subfolder (⌘E)")
    }
    func trashRejectsTitle(_ count: Int) -> String {
        t("Брак в Корзину (\(count))", "Trash Rejects (\(count))")
    }
    var trashRejectsHelp: String {
        t("Переместить весь отмеченный брак в Корзину macOS (⌘⇧⌫)", "Move all rejected photos to macOS Trash (⌘⇧⌫)")
    }
    var summaryShortTitle: String { t("Итоги", "Summary") }

    func emptyFilterMessage(_ filter: FilmstripFilter) -> String {
        switch filter {
        case .all:
            return t("Нет фотографий", "No photos")
        case .picks:
            return t("Пока нет отмеченных лучших кадров (нажмите \(keys.p))", "No Pick-flagged photos yet (press \(keys.p))")
        case .issues:
            return t("Кадры с ошибками не найдены", "No photos with issues found")
        case .rejects:
            return t("Пока нет кадров, отмеченных как брак (нажмите \(keys.x))", "No Reject-flagged photos yet (press \(keys.x))")
        }
    }

    // MARK: - Histogram
    func histogramChannelHelp(_ channel: HistogramChannel) -> String {
        switch channel {
        case .all:
            return t("Показать каналы RGB вместе с яркостью", "Show RGB channels together with luminance")
        case .rgb:
            return t("Показать только цветовые каналы RGB", "Show RGB color channels only")
        case .luminance:
            return t("Показать только яркостную гистограмму", "Show luminance histogram only")
        }
    }
    var meanLumaPrefix: String { t("Ярк.", "Luma") }
    var shadowsLabel: String { t("Тени", "Shadows") }
    var highlightsLabel: String { t("Света", "Highlights") }

    // MARK: - Inspector
    var sectionHistogram: String { t("ГИСТОГРАММА", "HISTOGRAM") }
    var sectionShootingParams: String { t("ПАРАМЕТРЫ СЪЁМКИ", "SHOOTING PARAMETERS") }
    var sectionCoach: String { t("ФОТО-ТРЕНЕР", "PHOTO COACH") }
    var sectionCameraOptics: String { t("КАМЕРА И ОПТИКА", "CAMERA & OPTICS") }
    var sectionExposureCapture: String { t("ЭКСПОЗИЦИЯ И СЪЁМКА", "EXPOSURE & CAPTURE") }
    var sectionFile: String { t("ФАЙЛ", "FILE") }
    var calculatingHistogram: String { t("Расчёт гистограммы…", "Calculating histogram…") }
    var noHistogramData: String { t("Нет данных гистограммы", "No histogram data") }
    var noExifData: String { t("EXIF-метаданные съёмки отсутствуют", "No EXIF shooting metadata") }

    var labelShutter: String { t("Выдержка", "Shutter") }
    var labelAperture: String { t("Диафрагма", "Aperture") }
    var labelISO: String { "ISO" }
    var labelBias: String { t("Коррекция", "Bias") }
    var labelCamera: String { t("Камера", "Camera") }
    var labelLens: String { t("Объектив", "Lens") }
    var labelFocal: String { t("Фокусное", "Focal") }
    var labelMaxAperture: String { t("Макс. светосила", "Max Aperture") }
    var labelProgram: String { t("Режим", "Mode") }
    var labelMetering: String { t("Экспозамер", "Metering") }
    var labelFlash: String { t("Вспышка", "Flash") }
    var labelWB: String { t("Баланс белого", "White Balance") }
    var labelCaptureDate: String { t("Дата съёмки", "Captured") }
    var labelSubfolder: String { t("Подпапка", "Subfolder") }
    var labelFormat: String { t("Формат", "Format") }
    var labelResolution: String { t("Разрешение", "Resolution") }
    var labelSize: String { t("Размер", "Size") }
    var labelProfile: String { t("Профиль", "Profile") }
    var labelFileName: String { t("Имя файла", "File Name") }
    var flashFiredText: String { t("Сработала", "Fired") }
    var flashOffText: String { t("Не сработала", "Did not fire") }
    var wbAutoText: String { t("Авто", "Auto") }
    var wbManualText: String { t("Ручной", "Manual") }

    // MARK: - Coach
    var cameraProfileButtonHelp: String {
        t("Настройки камеры и языка: потолок ISO, стабилизатор, кроп-фактор, язык", "Camera & language settings: ISO ceiling, stabilization, crop factor, language")
    }
    var cameraProfileTitle: String { t("Профиль камеры и язык", "Camera Profile & Language") }
    var isoCeilingTitle: String { t("Рабочий потолок ISO", "Comfortable ISO ceiling") }
    var stabilizationTitle: String { t("Стабилизатор (IBIS / OIS)", "Stabilization (IBIS / OIS)") }
    var stabilizationSubtitle: String { t("Добавляет +2.5 стопа запаса для статики", "Adds +2.5 stops of margin for static scenes") }
    var cropFactorTitle: String { t("Кроп-фактор (если нет в EXIF)", "Crop factor (EXIF fallback)") }
    var coachInsufficientData: String { t("Недостаточно данных для анализа съёмки", "Not enough data to analyze this photo") }
    var coachCheckingVision: String { t("Проверка резкости и горизонта (Vision)…", "Checking sharpness & horizon (Vision)…") }
    var coachAnalyzing: String { t("Анализ параметров съёмки…", "Analyzing shooting parameters…") }
    var coachEmptyPrompt: String { t("Откройте фото для разбора ошибок и рекомендаций", "Open a photo for critique and recommendations") }
    var coachExposureOK: String { t("Экспозиция в порядке", "Exposure looks good") }
    var coachSubjectPrefix: String { t("Сюжет:", "Genre:") }
    var coachSafeShutterPrefix: String { t("Порог с рук: ≤", "Handheld floor: ≤") }
    var coachBeginnerSafeShutterPrefix: String { t("Безопаснее быстрее", "Safer faster than") }
    var coachSkillLevelTitle: String { t("Уровень объяснений", "Explanation level") }
    var coachSkillLevelHelp: String {
        t(
            "Переключить уровень объяснений: Новичок (простой язык, шкалы и мини-уроки) или Про (краткие технические данные)",
            "Switch explanation level: Beginner (plain language, gauges & mini-lessons) or Pro (concise technical notes)"
        )
    }
    var coachCompareHeaderParam: String { t("Параметр", "Setting") }
    var coachCompareHeaderNow: String { t("Сейчас", "Now") }
    var coachCompareHeaderBetter: String { t("Лучше", "Better") }
    var coachCameraRecipeHeader: String { t("На камере в следующий раз", "On your camera next time") }
    var coachMiniLessonTitle: String { t("Почему так? Мини-урок", "Why? Mini-lesson") }
    var coachMiniLessonHelp: String {
        t("Раскрыть или скрыть простое объяснение", "Expand or collapse the beginner explanation")
    }

    func zebraInlineTitle(isVisible: Bool) -> String {
        isVisible ? t("Скрыть зебру (\(keys.j))", "Hide zebra (\(keys.j))") : t("Показать зебру (\(keys.j))", "Show zebra (\(keys.j))")
    }
    var faceZoomInlineTitle: String { t("На лицо 100% (\(keys.f))", "Face 100% (\(keys.f))") }
    func boxesInlineTitle(isVisible: Bool) -> String {
        isVisible ? t("Скрыть (\(keys.v))", "Hide (\(keys.v))") : t("Рамки (\(keys.v))", "Boxes (\(keys.v))")
    }
    func horizonInlineTitle(isVisible: Bool) -> String {
        isVisible ? t("Скрыть горизонт (\(keys.v))", "Hide horizon (\(keys.v))") : t("Горизонт (\(keys.v))", "Horizon (\(keys.v))")
    }
    var straightenInlineTitle: String { t("Выровнять (\(keys.e))", "Straighten (\(keys.e))") }
    var straightenInlineHelp: String {
        t("Открыть редактирование и автоматически выровнять горизонт по Vision (\(keys.e))", "Open Edit Mode and auto-straighten horizon with Vision (\(keys.e))")
    }
    func gridInlineTitle(isVisible: Bool) -> String {
        isVisible ? t("Скрыть сетку (\(keys.g))", "Hide grid (\(keys.g))") : t("Сетка (\(keys.g))", "Grid (\(keys.g))")
    }

    // MARK: - AI Coach
    var aiCoachCardTitle: String { t("AI-ТРЕНИНГ", "AI COACH") }
    var aiCoachAskButton: String { t("Спросить AI-тренера (\(keys.a))", "Ask AI Coach (\(keys.a))") }
    var aiCoachAskButtonHelp: String {
        t("Запросить AI-разбор композиции, света и предложение кадрирования (\(keys.a))", "Request an AI critique of composition, light, and suggested crop (\(keys.a))")
    }
    var aiCoachRefreshHelp: String {
        t("Повторно запросить AI-разбор этого кадра", "Re-run AI critique for this photo")
    }
    var aiCoachCancelButton: String { t("Отмена", "Cancel") }
    var aiCoachCancelHelp: String { t("Остановить текущий AI-запрос", "Cancel the active AI request") }
    var aiCoachSettingsHelp: String {
        t("Настроить провайдер AI: Google Gemini API или локальный Ollama / OpenAI URL", "Configure AI provider: Google Gemini API or local Ollama / OpenAI URL")
    }
    var aiCoachAnalyzingText: String { t("AI анализирует композицию и свет…", "AI is analyzing composition & light…") }
    func aiCoachStageLabel(_ stage: AICoachProgressStage) -> String {
        switch stage {
        case .preparing:
            return t("Подготовка кадра для AI…", "Preparing photo for AI…")
        case .analyzing:
            return aiCoachAnalyzingText
        case .saving:
            return t("Сохранение рекомендаций…", "Saving recommendations…")
        }
    }
    var aiCoachBackgroundHint: String {
        t("Можно листать фото — анализ продолжится в фоне", "You can browse other photos — analysis continues in background")
    }
    var aiCoachFilmstripAnalyzingTooltip: String {
        t("Идёт AI-анализ…", "AI analysis in progress…")
    }
    var aiCoachFilmstripAvailableTooltip: String {
        t("Доступна рекомендация AI-тренера", "AI Coach recommendation available")
    }
    func aiCoachActiveProgressHelp(count: Int) -> String {
        if count == 1 {
            return t("Идёт AI-анализ 1 кадра — нажмите, чтобы перейти к нему", "AI is analyzing 1 photo — click to jump to it")
        }
        return t("Идёт AI-анализ кадров: \(count) — нажмите, чтобы перейти", "AI is analyzing \(count) photos — click to jump")
    }
    var aiCoachStrengthsHeader: String { t("Что получилось хорошо", "What works well") }
    var aiCoachImprovementsHeader: String { t("Композиция и свет — что улучшить", "Composition & light improvements") }
    var aiCoachNextTimeHeader: String { t("На следующей съёмке", "Next time you shoot") }
    var aiCoachSuggestedCropHeader: String { t("Предложенное кадрирование", "Suggested crop") }
    func aiCoachPreviewCropTitle(isPreviewing: Bool) -> String {
        isPreviewing ? t("Скрыть рамку", "Hide overlay") : t("Показать на фото", "Preview on photo")
    }
    var aiCoachPreviewCropHelp: String {
        t("Показать или скрыть предложенную AI рамку кадрирования поверх снимка", "Show or hide the AI suggested crop frame over the photo")
    }
    var aiCoachApplyCropTitle: String { t("Применить кроп", "Apply crop") }
    var aiCoachApplyCropHelp: String {
        t("Открыть редактирование и применить предложенное AI кадрирование (неразрушающе)", "Open Edit Mode and apply the AI suggested crop non-destructively")
    }
    var aiCoachMissingGeminiKeyPrompt: String {
        t("Укажите API-ключ Google Gemini или переключитесь на локальный Ollama.", "Enter a Google Gemini API key or switch to local Ollama.")
    }
    var aiCoachSettingsTitle: String { t("Настройки AI-тренера", "AI Coach Settings") }
    var aiCoachProviderTitle: String { t("Провайдер", "Provider") }
    var aiCoachAPIKeyTitle: String { t("API-ключ", "API Key") }
    var aiCoachAPIKeyOptionalTitle: String { t("API-ключ (необязательно для Ollama)", "API Key (optional for Ollama)") }
    var aiCoachUsingEnvKeyBadge: String { t("Используется GEMINI_API_KEY из окружения", "Using GEMINI_API_KEY from environment") }
    var aiCoachKeyStorageNote: String {
        t("Ключ хранится локально с правами 0600 только для вашего пользователя.", "Stored locally with 0600 owner-only permissions.")
    }
    var aiCoachBaseURLTitle: String { t("URL сервера (Ollama / OpenAI)", "Server URL (Ollama / OpenAI)") }
    var aiCoachModelTitle: String { t("Модель", "Model") }
    var aiCoachRefreshModelsHelp: String {
        t("Загрузить актуальный список моделей с сервера", "Fetch live list of available models from server")
    }
    var aiCoachSelectModelMenuHelp: String {
        t("Выбрать модель из списка", "Choose a model from the list")
    }
    func aiCoachModelsFetchedCount(_ count: Int) -> String {
        t("Найдено на сервере: \(count)", "Found on server: \(count)")
    }
    var aiCoachRecommendedPresetsLabel: String { t("Рекомендуемые", "Recommended") }
    var aiCoachServerModelsLabel: String { t("Доступные на сервере", "Available on server") }
    var aiCoachSaveAndRunButton: String { t("Сохранить и спросить AI", "Save & Ask AI") }
    var aiCoachSaveButton: String { t("Сохранить", "Save") }
    var aiCoachSaveAndRunHelp: String {
        t("Сохранить настройки AI-тренера и сразу проанализировать текущий кадр", "Save AI Coach settings and analyze the current photo")
    }
    var aiCoachSaveHelp: String {
        t("Сохранить настройки провайдера AI", "Save AI provider settings")
    }
    var aiCoachIdleHint: String {
        t("Нажмите кнопку выше, чтобы получить разбор композиции, света и идею кадрирования. Фото отправляется только по запросу.", "Click above for a critique of composition, light, and a crop suggestion. Photos are only sent on demand.")
    }
    var badgeAICoach: String { t("AI-тренер", "AI Coach") }
    var menuAskAICoach: String { t("Спросить AI-тренера (\(keys.a))", "Ask AI Coach (\(keys.a))") }

    // MARK: - Edit Mode
    func editButtonHelp(isEditing: Bool) -> String {
        if isEditing {
            return t("Закрыть редактирование (\(keys.e)). Return — сохранить копию рядом", "Close Edit Mode (\(keys.e)). Press Return to save a copy next to original")
        }
        return t("Редактирование: горизонт, обрезка, поворот (\(keys.e))", "Edit geometry: straighten, crop, rotate (\(keys.e))")
    }
    var peekOriginalButtonHelp: String {
        t("Сравнить с оригиналом (удерживайте или нажмите \\)", "Compare with original (press \\)")
    }
    var editPanelTitle: String { t("РЕДАКТИРОВАНИЕ", "EDIT GEOMETRY") }
    var editNonDestructiveBadge: String { t("Оригинал не меняется", "Non-destructive") }
    var editSectionStraighten: String { t("ГОРИЗОНТ", "STRAIGHTEN") }
    var editAutoVisionButton: String { t("Авто по Vision", "Auto (Vision)") }
    var editAutoVisionHelp: String {
        t("Выровнять горизонт по углу, найденному Apple Vision", "Auto-level horizon using the angle detected by Apple Vision")
    }
    func editAutoVisionUnavailableHelp() -> String {
        t("Apple Vision не нашёл уверенную линию горизонта на этом кадре", "Apple Vision did not detect a confident horizon line in this photo")
    }
    var editAngleResetHelp: String {
        t("Сбросить угол наклона в 0°", "Reset straighten angle to 0°")
    }
    var editNudgeMinusHelp: String {
        t("Повернуть на −0.5° против часовой стрелки", "Rotate −0.5° counter-clockwise")
    }
    var editNudgePlusHelp: String {
        t("Повернуть на +0.5° по часовой стрелке", "Rotate +0.5° clockwise")
    }
    var editSectionRotateFlip: String { t("ПОВОРОТ И ОТРАЖЕНИЕ", "ROTATE & FLIP") }
    var editRotateLeftHelp: String { t("Повернуть на 90° влево", "Rotate 90° left") }
    var editRotateRightHelp: String { t("Повернуть на 90° вправо", "Rotate 90° right") }
    var editFlipHorizontalHelp: String { t("Отразить по горизонтали", "Flip horizontally") }
    var editFlipVerticalHelp: String { t("Отразить по вертикали", "Flip vertically") }
    var editSectionCrop: String { t("ОБРЕЗКА", "CROP") }
    func editAspectPresetHelp(_ preset: CropAspectPreset) -> String {
        t("Установить пропорции обрезки: \(preset.localizedName(in: .russian))", "Set crop aspect ratio: \(preset.localizedName(in: .english))")
    }
    var editSwapOrientationTitle: String { t("Повернуть рамку", "Swap orientation") }
    var editSwapOrientationHelp: String {
        t("Переключить ориентацию рамки обрезки (горизонтальная ↔ вертикальная)", "Swap crop frame orientation (landscape ↔ portrait)")
    }
    var editPeekOriginalTitle: String { t("Оригинал (\\)", "Original (\\)") }
    var editShowEditedTitle: String { t("С правками (\\)", "Edited (\\)") }
    var editResetButton: String { t("Сбросить всё", "Reset All") }
    var editResetHelp: String {
        t("Сбросить поворот, отражение, наклон и обрезку к оригиналу", "Reset rotation, flip, straighten, and crop to original")
    }
    var editExportCopyButton: String { t("Сохранить копию рядом (↩)", "Save Copy Next to Original (↩)") }
    var editExportCopyHelp: String {
        t(
            "Сохранить JPEG-копию рядом с оригиналом (↩ или ⌘⇧E), выйти из редактирования и открыть копию. Никогда не перезаписывает файлы. Удерживайте Shift при клике, чтобы заменить оригинал",
            "Save an edited JPEG copy next to the original (↩ or ⌘⇧E), exit Edit Mode, and open the copy. Never overwrites existing files. Hold Shift while clicking to replace the original"
        )
    }
    var editReplaceOriginalButton: String { t("Заменить оригинал", "Replace Original") }
    var editReplaceUnsupportedButton: String { t("Нельзя заменить RAW", "Cannot Replace RAW") }
    var editReplaceOriginalHelp: String {
        t(
            "Перезаписать исходный файл правками с сохранением EXIF (нельзя отменить)",
            "Overwrite the original file with edits while preserving EXIF (cannot be undone)"
        )
    }
    var editReplaceUnsupportedHelp: String {
        t(
            "Файлы этого формата (например, RAW) нельзя перезаписать напрямую — отпустите Shift, чтобы сохранить JPEG-копию",
            "This format (such as RAW) cannot be overwritten directly — release Shift to save a JPEG copy"
        )
    }
    var editExportingLabel: String { t("Экспорт…", "Exporting…") }
    var editReplacingLabel: String { t("Замена…", "Replacing…") }
    var editCropDimensionsLabel: String { t("Итоговый размер", "Output size") }
    var editEditedBadge: String { t("Изменён", "Edited") }
    var editToastSaved: String { t("Правки сохранены", "Edits saved") }
    var editToastReset: String { t("Сброшено к оригиналу", "Reset to original") }
    var editToastAutoLeveled: String { t("Горизонт выровнен", "Horizon leveled") }
    var editToastExported: String { t("Сохранено:", "Saved:") }
    var editToastExportFailed: String { t("Ошибка экспорта", "Export failed") }
    var editToastReplaced: String { t("Оригинал заменён:", "Replaced original:") }
    var editToastReplaceFailed: String { t("Ошибка замены", "Replace failed") }
    var editToastReplaceUnsupported: String {
        t("Этот формат нельзя перезаписать напрямую", "This format cannot be overwritten directly")
    }
    var editCancelHelp: String { t("Отменить несохранённые правки (Esc)", "Discard unsaved changes (Esc)") }
    var editCancelButton: String { t("Отмена (Esc)", "Cancel (Esc)") }
    var badgeEdit: String { t("Правки", "Edit") }

    // MARK: - Session Summary
    var summaryTitle: String { t("Итоги съёмки", "Session Summary") }
    var summaryCloseHelp: String { t("Закрыть окно «Итоги съёмки» (Esc)", "Close Session Summary (Esc)") }
    var summaryScanning: String { t("Фоновый разбор EXIF по папке…", "Scanning folder EXIF in background…") }
    var summaryStatFrames: String { t("Кадров", "Photos") }
    var summaryStatIssues: String { t("С ошибками", "With Issues") }
    var summaryStatMedianISO: String { t("Медиана ISO", "Median ISO") }
    var summaryStatOptics: String { t("Частая оптика", "Top Optics") }
    var summaryTopIssuesHeader: String { t("ЧАСТЫЕ ОШИБКИ ЗА СЪЁМКУ", "TOP ISSUES IN THIS SHOOT") }
    var summaryNoIssues: String {
        t("Повторяющихся ошибок по EXIF в этой папке не найдено. Отличная съёмка!", "No recurring EXIF issues found in this folder. Great shoot!")
    }
    var summaryFootnote: String {
        t("Фоновый скан оценивает EXIF всей папки; гистограмма и Apple Vision выполняются для открытого кадра.", "Background scan evaluates EXIF across all photos; histogram and Apple Vision run for the current frame.")
    }
    var summaryJumpButton: String { t("Перейти", "Jump") }
    var summaryJumpHelp: String { t("Открыть первый кадр с этой ошибкой", "Jump to the first photo with this issue") }
    var summaryShowAllButton: String { t("Показать все кадры", "Show all photos") }
    var summaryShowIssuesButton: String { t("Только с ошибками", "Issues only") }
    var summaryFilterToggleHelp: String {
        t("Переключить фильтр ленты миниатюр", "Toggle filmstrip issue filter")
    }
    var summaryNoData: String {
        t("Нет данных для сводки — откройте папку с фотографиями.", "No data yet — open a folder with photos.")
    }

    // MARK: - Welcome
    var welcomeSubtitle: String {
        t("Перетащите фото или папку в окно,\nлибо выберите их вручную", "Drag a photo or folder into this window,\nor choose one manually")
    }
    var welcomeOpenButton: String { t("Открыть фото или папку", "Open Photo or Folder") }
    var badgeNavigate: String { t("Листать", "Navigate") }
    var badgeZoom: String { t("Зум 100%", "Zoom 100%") }
    var badgeInspector: String { t("EXIF и гистограмма", "EXIF & Histogram") }
    var badgeCoachPanel: String { t("Панель разбора", "Analysis Panel") }
    var badgeZebra: String { t("Зебра", "Zebra") }
    var badgeGrid: String { t("Сетка", "Grid") }
    var badgeCull: String { t("Лучшее / Брак", "Pick / Reject") }
    var badgeFace: String { t("Лицо 100%", "Face 100%") }
    var badgeVision: String { t("Рамки Vision", "Vision Boxes") }
    var badgeFilmstrip: String { t("Лента", "Filmstrip") }
    var badgeClean: String { t("Чистый экран", "Clean Mode") }
    var doubleClickShort: String { t("2×клик", "2×click") }

    // MARK: - Menus
    var menuOpen: String { t("Открыть фото или папку…", "Open Photo or Folder…") }
    var menuView: String { t("Вид", "View") }
    var menuFit: String { t("Вписать в экран", "Fit to Window") }
    var menuActualSize: String { t("Масштаб 100%", "Actual Size (100%)") }
    var menuFaceZoom: String { t("Зум 100% на лицо / объект", "Zoom 100% to Face / Subject") }
    func menuVisionOverlay(_ visible: Bool) -> String { visible ? t("Скрыть рамки и горизонт", "Hide Sharpness Boxes & Horizon") : t("Показать рамки и горизонт", "Show Sharpness Boxes & Horizon") }
    var menuSessionSummary: String { t("Итоги съёмки…", "Session Summary…") }
    func menuLeftSidebar(_ visible: Bool) -> String { visible ? t("Скрыть панель разбора (\(keys.c))", "Hide Analysis Panel (\(keys.c))") : t("Показать панель разбора (\(keys.c))", "Show Analysis Panel (\(keys.c))") }
    func menuInspector(_ visible: Bool) -> String { visible ? t("Скрыть инспектор EXIF (\(keys.i))", "Hide EXIF Inspector (\(keys.i))") : t("Показать инспектор EXIF (\(keys.i))", "Show EXIF Inspector (\(keys.i))") }
    var menuLayoutSubmenu: String { t("Расположение панелей", "Panel Layout") }
    var menuCustomizeLayout: String { t("Настроить панели и элементы…", "Customize Panels & Widgets…") }
    func menuZebra(_ visible: Bool) -> String { visible ? t("Скрыть подсветку пересветов", "Hide Clipping Zebra") : t("Подсветка пересветов и теней", "Highlight & Shadow Zebra") }
    func menuGrid(_ visible: Bool) -> String { visible ? t("Скрыть сетку третей", "Hide Rule of Thirds Grid") : t("Показать сетку третей", "Show Rule of Thirds Grid") }
    func menuFilmstrip(_ visible: Bool) -> String { visible ? t("Скрыть ленту миниатюр", "Hide Filmstrip") : t("Показать ленту миниатюр", "Show Filmstrip") }
    func menuCleanMode(_ active: Bool) -> String { active ? t("Выйти из чистого экрана", "Exit Clean Mode") : t("Чистый экран", "Clean Mode") }
    func menuEditMode(_ active: Bool) -> String { active ? t("Завершить редактирование (\(keys.e))", "Finish Editing (\(keys.e))") : t("Редактировать геометрию (\(keys.e))", "Edit Geometry (\(keys.e))") }
    var menuExportEditedCopy: String { t("Сохранить копию с правками рядом…", "Save Edited Copy Next to Original…") }
    var menuResetEdits: String { t("Сбросить правки текущего кадра", "Reset Edits for Current Photo") }

    var menuCulling: String { t("Отбор", "Culling") }
    var menuMarkPick: String { t("Отметить «Лучшее» (\(keys.p))", "Flag as Pick (\(keys.p))") }
    var menuMarkReject: String { t("Отметить «Брак» (\(keys.x))", "Flag as Reject (\(keys.x))") }
    var menuClearFlag: String { t("Снять метку (\(keys.u))", "Clear Flag (\(keys.u))") }
    var menuExportSelected: String { t("Скопировать лучшие в Selected/…", "Copy Picks to Selected/…") }
    var menuTrashCurrent: String { t("Удалить текущий кадр в Корзину…", "Move Current Photo to Trash…") }
    var menuTrashRejects: String { t("Удалить отмеченный брак в Корзину…", "Move Rejected Photos to Trash…") }

    // MARK: - Toasts & Dialogs
    var toastFlagCleared: String { t("Метка снята", "Flag cleared") }
    var toastPicked: String { t("Лучшее", "Picked") }
    var toastRejected: String { t("Брак", "Rejected") }
    var dialogTrashRejectsTitle: String { t("Переместить отмеченный брак в Корзину?", "Move rejected photos to Trash?") }
    var dialogTrashCurrentTitle: String { t("Переместить текущий кадр в Корзину?", "Move current photo to Trash?") }
    var dialogMoveToTrash: String { t("В Корзину", "Move to Trash") }
    var dialogMoveToTrashShortcutHint: String { t("Пробел", "Space") }
    var dialogMoveToTrashHelp: String {
        t("Подтвердить перемещение в Корзину macOS (Пробел)", "Confirm moving to macOS Trash (Space)")
    }
    var dialogCancel: String { t("Отмена", "Cancel") }
    var dialogCancelHelp: String {
        t("Отменить удаление (Esc)", "Cancel deletion (Esc)")
    }
}
