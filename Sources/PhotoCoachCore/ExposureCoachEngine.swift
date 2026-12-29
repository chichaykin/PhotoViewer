import Foundation

public struct ExposureCoachEngine: PhotoAnalyzerProtocol, Sendable {
    public init() {}

    public func analyze(
        metadata: PhotoMetadata,
        histogram: HistogramData?,
        vision: VisionAnalysisResult?,
        profile: CameraProfile,
        genre: SceneGenre,
        skillLevel: CoachSkillLevel,
        language: ResolvedLanguage
    ) -> PhotoCoachReport {
        func t(_ ru: String, _ en: String) -> String {
            language == .russian ? ru : en
        }

        func formatShutter(_ seconds: Double) -> String {
            let base = PhotoMetadata(exposureTimeSeconds: seconds).formattedShutterSpeed ?? "—"
            return language == .english ? base.replacingOccurrences(of: " с", with: " s") : base
        }

        func formatAperture(_ value: Double) -> String {
            PhotoMetadata(fNumber: value).formattedAperture ?? "—"
        }

        let effectiveGenre = Self.resolveEffectiveGenre(requested: genre, metadata: metadata, profile: profile)
        let isBeginner = skillLevel == .beginner

        let hasAnyData = metadata.hasShootingMetadata || histogram != nil || vision != nil
        guard hasAnyData else {
            return PhotoCoachReport(
                findings: [],
                overallSeverity: .good,
                effectiveGenre: effectiveGenre,
                safeShutterThresholdSeconds: nil,
                summaryHeadline: t("Нет данных для анализа", "No data to analyze"),
                hasMetadata: false
            )
        }

        let eqFocal = profile.effectiveFocalLength35mm(for: metadata) ?? 50.0
        let handShakeLimit = 1.0 / max(24.0, eqFocal)
        let stabilizedHandLimit = profile.hasStabilization
            ? min(0.5, handShakeLimit * pow(2.0, profile.stabilizationStops))
            : handShakeLimit

        let rawSafeShutter: Double
        switch effectiveGenre {
        case .staticScene:
            rawSafeShutter = min(0.5, stabilizedHandLimit)
        case .auto:
            rawSafeShutter = min(stabilizedHandLimit, profile.hasStabilization ? (1.0 / 30.0) : (1.0 / 60.0))
        case .portrait:
            rawSafeShutter = min(stabilizedHandLimit, 1.0 / 100.0)
        case .motion:
            // Stabilization compensates hand shake, not moving subjects.
            rawSafeShutter = min(handShakeLimit, 1.0 / 320.0)
        }

        let safeShutter = ExposureMath.snapShutterAtLeastAsFastAs(rawSafeShutter)
        let safeShutterStr = formatShutter(safeShutter)
        var findings: [CoachFinding] = []
        var hasShutterShakeWarning = false

        // 1. Shutter speed & shake / motion risk
        if let shutter = metadata.exposureTimeSeconds, shutter > 0 {
            let currentShutterStr = formatShutter(shutter)
            let eqFocalInt = Int(eqFocal.rounded())

            if shutter >= 1.0 && (metadata.iso ?? 100) <= 200 && (metadata.fNumber ?? 8.0) >= 8.0
                && (effectiveGenre == .staticScene || effectiveGenre == .auto) {
                findings.append(
                    CoachFinding(
                        id: "shutter.tripod",
                        category: .shutterShake,
                        severity: .tip,
                        title: t("Длинная выдержка — похоже на штатив", "Long exposure — looks like a tripod shot"),
                        explanation: isBeginner
                            ? t(
                                "Затвор был открыт \(currentShutterStr) при низком ISO — так обычно снимают со штатива (вода, ночной город, звёзды).",
                                "The shutter stayed open for \(currentShutterStr) at low ISO — typical for tripod shots (waterfalls, night city, stars)."
                            )
                            : t(
                                "Выдержка \(currentShutterStr) при низком ISO и закрытой диафрагме отлична для съёмки со штатива.",
                                "Exposure \(currentShutterStr) at low ISO and stopped-down aperture suits tripod shooting."
                            ),
                        recommendation: isBeginner
                            ? t(
                                "Если снимали с рук, в следующий раз ставьте быстрее \(safeShutterStr) — иначе кадр размоется.",
                                "If shooting handheld next time, use a shutter faster than \(safeShutterStr) to avoid blur."
                            )
                            : t(
                                "С рук укоротите выдержку минимум до \(safeShutterStr).",
                                "Handheld, shorten shutter speed to at least \(safeShutterStr)."
                            ),
                        cameraRecipe: isBeginner ? t(
                            "Для штатива отключите стабилизатор на объективе/камере и включите таймер 2 с, чтобы не трясти кнопку спуска.",
                            "On a tripod, turn off image stabilization and use a 2-second self-timer to avoid shutter press shake."
                        ) : nil,
                        miniLesson: isBeginner ? t(
                            "Длинная выдержка собирает много света и размывает движение (например, превращает воду в «шёлк»), поэтому камера должна стоять абсолютно неподвижно.",
                            "A long exposure gathers more light and blurs motion (turning water silky), so the camera must stay completely still."
                        ) : nil
                    )
                )
            } else if shutter > safeShutter * 1.15 {
                hasShutterShakeWarning = true
                let stopsSlow = log2(shutter / safeShutter)
                let speedFactor = shutter / safeShutter
                let factorText = String(format: "%.1f", speedFactor)
                let severity: FindingSeverity = stopsSlow >= 1.5 ? .critical : .warning
                let primaryWasSharp = vision?.primarySubject?.sharpnessLevel == .sharp

                let suggested: ExposureSetting?
                if let f = metadata.fNumber, let iso = metadata.iso {
                    suggested = ExposureMath.suggestFasterShutter(
                        currentShutter: shutter,
                        currentFNumber: f,
                        currentISO: iso,
                        targetMaxShutter: safeShutter,
                        lensMaxAperture: metadata.maxApertureFNumber
                    )
                } else {
                    suggested = nil
                }

                let targetPos = 0.62
                let currentPos = min(0.56, max(0.06, targetPos - (stopsSlow * 0.22)))
                let gauge = CoachGauge(
                    leftLabel: t("Медленно (смаз)", "Slow (blur)"),
                    rightLabel: t("Быстро (резко)", "Fast (sharp)"),
                    currentLabel: currentShutterStr,
                    targetLabel: safeShutterStr,
                    currentPosition: currentPos,
                    targetPosition: targetPos,
                    direction: .higherIsBetter
                )

                let stabNote = profile.hasStabilization && (effectiveGenre == .portrait || effectiveGenre == .motion)
                    ? t(" Стабилизатор гасит дрожание рук, но не замораживает движение объекта.", " Stabilization reduces hand shake, but does not freeze subject motion.")
                    : ""

                let title: String
                if primaryWasSharp && isBeginner {
                    title = t("Кадр резкий, но риск смаза был высоким", "Shot stayed sharp, but shake risk was high")
                } else if isBeginner {
                    if eqFocalInt >= 100 {
                        title = severity == .critical
                            ? t("Большой риск смаза на сильном зуме", "High blur risk at strong zoom")
                            : t("Кадр легко смазать на сильном зуме", "Easy to blur at strong zoom")
                    } else if effectiveGenre == .motion {
                        title = t("Выдержка медленная для движения", "Shutter is too slow for motion")
                    } else {
                        title = severity == .critical
                            ? t("Большой риск смазать кадр", "High risk of motion blur")
                            : t("Затвор был открыт слишком долго", "Shutter stayed open too long")
                    }
                } else {
                    title = severity == .critical
                        ? t("Высокий риск смаза", "High shake risk")
                        : t("Длинная выдержка для этого сюжета", "Slow shutter speed for this genre")
                }

                let explanation: String
                if isBeginner {
                    let zoomPhrase: String
                    if eqFocalInt >= 100 {
                        zoomPhrase = t(
                            "Вы сильно приблизили сцену (\(eqFocalInt) мм, как в бинокль) — при этом заметно малейшее дрожание рук.",
                            "You zoomed in tightly (\(eqFocalInt) mm, like binoculars) — even tiny hand tremor shows up."
                        )
                    } else {
                        zoomPhrase = t(
                            "На \(eqFocalInt) мм камера чувствительна к дрожанию рук и движению людей.",
                            "At \(eqFocalInt) mm, the camera picks up hand shake and small movements."
                        )
                    }
                    let sharpAck = primaryWasSharp
                        ? t(" На этом фото вы удержали камеру, но в серии легко получить брак.", " You held steady here, though similar shots often turn out soft.")
                        : ""
                    explanation = "\(zoomPhrase) \(t("Выдержка \(currentShutterStr) в \(factorText)× медленнее безопасной (\(safeShutterStr)).", "Shutter \(currentShutterStr) is \(factorText)× slower than safe (\(safeShutterStr))."))\(stabNote)\(sharpAck)"
                } else {
                    explanation = t(
                        "Выдержка \(currentShutterStr) на экв. \(eqFocalInt) мм длиннее безопасного порога \(safeShutterStr) примерно на \(String(format: "%.1f", stopsSlow)) стопа.\(stabNote)",
                        "Shutter \(currentShutterStr) at \(eqFocalInt) mm eq. is ~\(String(format: "%.1f", stopsSlow)) stops slower than safe threshold \(safeShutterStr).\(stabNote)"
                    )
                }

                let recommendation: String
                var changes: [ExposureChangeRow] = []
                if let suggested, let curF = metadata.fNumber, let curISO = metadata.iso {
                    let sugShutterStr = formatShutter(suggested.shutterSeconds)
                    let sugFStr = formatAperture(suggested.fNumber)
                    let curFStr = formatAperture(curF)
                    let sugFactor = String(format: "%.1f", shutter / suggested.shutterSeconds)

                    if isBeginner {
                        recommendation = t(
                            "Поставьте выдержку быстрее, чтобы убрать смаз — яркость фото останется такой же.",
                            "Use a faster shutter to prevent blur — brightness will stay the same."
                        )
                        changes = [
                            ExposureChangeRow(
                                id: "shutter",
                                parameter: t("Выдержка", "Shutter"),
                                currentValue: currentShutterStr,
                                suggestedValue: sugShutterStr,
                                reason: t("в \(sugFactor)× быстрее — убирает смаз", "\(sugFactor)× faster — avoids blur"),
                                didChange: true
                            ),
                            ExposureChangeRow(
                                id: "aperture",
                                parameter: t("Диафрагма", "Aperture"),
                                currentValue: curFStr,
                                suggestedValue: sugFStr,
                                reason: abs(suggested.fNumber - curF) > 0.1
                                    ? t("шире — впускает больше света", "wider — lets in more light")
                                    : t("без изменений", "unchanged"),
                                didChange: abs(suggested.fNumber - curF) > 0.1
                            ),
                            ExposureChangeRow(
                                id: "iso",
                                parameter: "ISO",
                                currentValue: "\(curISO)",
                                suggestedValue: "\(suggested.iso)",
                                reason: suggested.iso > curISO
                                    ? t("выше, чтобы кадр не стал темнее", "higher to keep brightness")
                                    : t("без изменений", "unchanged"),
                                didChange: suggested.iso != curISO
                            )
                        ]
                    } else {
                        recommendation = t(
                            "Эквивалентная пара: \(sugShutterStr) · \(sugFStr) · ISO \(suggested.iso).",
                            "Equivalent setting: \(sugShutterStr) · \(sugFStr) · ISO \(suggested.iso)."
                        )
                    }
                } else {
                    recommendation = t(
                        "Укоротите выдержку до \(safeShutterStr) или быстрее, компенсировав свет диафрагмой или ISO.",
                        "Shorten shutter speed to \(safeShutterStr) or faster, compensating with aperture or ISO."
                    )
                }

                let recipe = isBeginner ? t(
                    "Включите режим S (или Tv), поставьте выдержку \(safeShutterStr) и оставьте Авто-ISO — камера сама подберёт яркость. Проверьте, включён ли стабилизатор.",
                    "Switch to S (or Tv) mode, dial in \(safeShutterStr), and keep Auto-ISO on so brightness stays balanced. Make sure stabilization is enabled."
                ) : nil

                let lesson = isBeginner ? t(
                    "В дробях большее число внизу означает более короткий миг: \(safeShutterStr) быстрее, чем \(currentShutterStr). На большом зуме картинка дрожит сильнее — как в бинокль без упора. Лучше немного поднять ISO, чем получить смазанный кадр.",
                    "A larger bottom number in a fraction means a briefer moment: \(safeShutterStr) is faster than \(currentShutterStr). Strong zoom magnifies hand shake just like binoculars. Raising ISO slightly is far better than a blurry photo."
                ) : nil

                findings.append(
                    CoachFinding(
                        id: "shutter.slow",
                        category: .shutterShake,
                        severity: severity,
                        title: title,
                        explanation: explanation,
                        recommendation: recommendation,
                        suggestedExposure: suggested,
                        exposureChanges: changes,
                        cameraRecipe: recipe,
                        miniLesson: lesson,
                        gauge: gauge
                    )
                )
            }
        }

        // 2. High ISO & suboptimal exposure pair
        if let iso = metadata.iso, iso > profile.comfortableISOCeiling, !hasShutterShakeWarning {
            let ceiling = profile.comfortableISOCeiling
            let stopsAbove = log2(Double(iso) / Double(max(100, ceiling)))
            let isoGauge = CoachGauge(
                leftLabel: t("Чисто (низкое ISO)", "Clean (low ISO)"),
                rightLabel: t("Шум (высокое ISO)", "Noisy (high ISO)"),
                currentLabel: "ISO \(iso)",
                targetLabel: "≤ \(ceiling)",
                currentPosition: min(0.95, max(0.50, 0.45 + stopsAbove * 0.25)),
                targetPosition: 0.45,
                direction: .lowerIsBetter
            )

            if let shutter = metadata.exposureTimeSeconds, let f = metadata.fNumber,
               let better = ExposureMath.suggestLowerISO(
                   currentShutter: shutter,
                   currentFNumber: f,
                   currentISO: iso,
                   safeMaxShutter: safeShutter,
                   lensMaxAperture: metadata.maxApertureFNumber,
                   allowOpeningStoppedDownAperture: effectiveGenre != .staticScene
               ) {
                let severity: FindingSeverity = iso >= ceiling * 2 ? .warning : .tip
                let curShutterStr = formatShutter(shutter)
                let curFStr = formatAperture(f)
                let sugShutterStr = formatShutter(better.shutterSeconds)
                let sugFStr = formatAperture(better.fNumber)

                let shutterChanged = better.shutterSeconds > shutter * 1.15
                let apertureChanged = better.fNumber < f - 0.15

                var changes: [ExposureChangeRow] = []
                if isBeginner {
                    changes = [
                        ExposureChangeRow(
                            id: "shutter",
                            parameter: t("Выдержка", "Shutter"),
                            currentValue: curShutterStr,
                            suggestedValue: sugShutterStr,
                            reason: shutterChanged
                                ? t("длиннее — поймает больше света", "longer — gathers more light")
                                : t("без изменений", "unchanged"),
                            didChange: shutterChanged
                        ),
                        ExposureChangeRow(
                            id: "aperture",
                            parameter: t("Диафрагма", "Aperture"),
                            currentValue: curFStr,
                            suggestedValue: sugFStr,
                            reason: apertureChanged
                                ? t("шире — впускает больше света", "wider — lets in more light")
                                : t("без изменений", "unchanged"),
                            didChange: apertureChanged
                        ),
                        ExposureChangeRow(
                            id: "iso",
                            parameter: "ISO",
                            currentValue: "\(iso)",
                            suggestedValue: "\(better.iso)",
                            reason: t("ниже — меньше зерна и шума", "lower — cleaner, less noise"),
                            didChange: true
                        )
                    ]
                }

                let explanation: String
                let recommendation: String
                let cameraRecipe: String?

                if shutterChanged && !apertureChanged {
                    explanation = isBeginner
                        ? t(
                            "Камера подняла ISO до \(iso) (выше вашего лимита \(ceiling)), хотя выдержка \(curShutterStr) была короче, чем нужно — с рук безопасно снимать до \(sugShutterStr).",
                            "The camera raised ISO to \(iso) (above your \(ceiling) limit), even though \(curShutterStr) was faster than needed — handheld shooting is safe down to \(sugShutterStr)."
                        )
                        : t(
                            "ISO \(iso) превышает рабочий порог \(ceiling) при запасе по выдержке (\(curShutterStr) → \(sugShutterStr)).",
                            "ISO \(iso) exceeds \(ceiling) threshold with shutter headroom (\(curShutterStr) → \(sugShutterStr))."
                        )
                    recommendation = isBeginner
                        ? t(
                            "Удлините выдержку с \(curShutterStr) до \(sugShutterStr) — попадёт больше света, и ISO снизится до \(better.iso) при той же яркости.",
                            "Use a longer shutter (\(curShutterStr) → \(sugShutterStr)) to let in more light and drop ISO to \(better.iso) at the same brightness."
                        )
                        : t(
                            "Эквивалентная пара: \(sugShutterStr) · \(sugFStr) · ISO \(better.iso).",
                            "Equivalent setting: \(sugShutterStr) · \(sugFStr) · ISO \(better.iso)."
                        )
                    cameraRecipe = isBeginner ? t(
                        "В режиме A (Av) с Авто-ISO задайте минимальную выдержку \(sugShutterStr) (или снимите в S/Tv на \(sugShutterStr)) — камера не будет зря задирать ISO.",
                        "In A (Av) mode with Auto-ISO, set minimum shutter speed to \(sugShutterStr) (or shoot S/Tv at \(sugShutterStr)) so the camera won't raise ISO unnecessarily."
                    ) : nil
                } else if !shutterChanged && apertureChanged {
                    explanation = isBeginner
                        ? t(
                            "Камера подняла ISO до \(iso) (выше вашего лимита \(ceiling)), потому что диафрагма была сильно закрыта (\(curFStr)) и впускала мало света.",
                            "The camera raised ISO to \(iso) (above your \(ceiling) limit) because the aperture was stopped down to \(curFStr), letting in less light."
                        )
                        : t(
                            "ISO \(iso) превышает рабочий порог \(ceiling) при запасе по диафрагме (\(curFStr) → \(sugFStr)).",
                            "ISO \(iso) exceeds \(ceiling) threshold with aperture headroom (\(curFStr) → \(sugFStr))."
                        )
                    recommendation = isBeginner
                        ? t(
                            "Откройте диафрагму с \(curFStr) до \(sugFStr) — объектив впустит больше света, и ISO снизится до \(better.iso).",
                            "Open the aperture from \(curFStr) to \(sugFStr) so the lens gathers more light and ISO drops to \(better.iso)."
                        )
                        : t(
                            "Эквивалентная пара: \(sugShutterStr) · \(sugFStr) · ISO \(better.iso).",
                            "Equivalent setting: \(sugShutterStr) · \(sugFStr) · ISO \(better.iso)."
                        )
                    cameraRecipe = isBeginner ? t(
                        "Переключитесь в режим A (Av) и откройте диафрагму до \(sugFStr) — при Авто-ISO шум снизится автоматически.",
                        "Switch to A (Av) mode and open the aperture to \(sugFStr) — with Auto-ISO, noise will drop automatically."
                    ) : nil
                } else {
                    explanation = isBeginner
                        ? t(
                            "Камера подняла ISO до \(iso) (выше вашего лимита \(ceiling)), хотя выдержку можно было удлинить (\(curShutterStr) → \(sugShutterStr)), а диафрагму — открыть (\(curFStr) → \(sugFStr)).",
                            "The camera raised ISO to \(iso) (above your \(ceiling) limit), even though shutter could be slower (\(curShutterStr) → \(sugShutterStr)) and aperture wider (\(curFStr) → \(sugFStr))."
                        )
                        : t(
                            "ISO \(iso) превышает рабочий порог \(ceiling) при запасе по выдержке (\(curShutterStr) → \(sugShutterStr)) и диафрагме (\(curFStr) → \(sugFStr)).",
                            "ISO \(iso) exceeds \(ceiling) threshold with shutter (\(curShutterStr) → \(sugShutterStr)) and aperture (\(curFStr) → \(sugFStr)) headroom."
                        )
                    recommendation = isBeginner
                        ? t(
                            "Удлините выдержку до \(sugShutterStr) и откройте диафрагму до \(sugFStr) — ISO снизится до \(better.iso) без потери яркости.",
                            "Lengthen shutter to \(sugShutterStr) and open aperture to \(sugFStr) to drop ISO to \(better.iso) without darkening the shot."
                        )
                        : t(
                            "Эквивалентная пара: \(sugShutterStr) · \(sugFStr) · ISO \(better.iso).",
                            "Equivalent setting: \(sugShutterStr) · \(sugFStr) · ISO \(better.iso)."
                        )
                    cameraRecipe = isBeginner ? t(
                        "Откройте диафрагму до \(sugFStr) в режиме A (Av) и задайте в Авто-ISO минимальную выдержку \(sugShutterStr) — камера сама снизит ISO.",
                        "Open the aperture to \(sugFStr) in A (Av) mode and set Auto-ISO minimum shutter to \(sugShutterStr) so the camera lowers ISO automatically."
                    ) : nil
                }

                findings.append(
                    CoachFinding(
                        id: "iso.suboptimal",
                        category: .isoNoise,
                        severity: severity,
                        title: isBeginner
                            ? t("Можно было снять с меньшим шумом", "Could have been cleaner (less noise)")
                            : t("Можно было снизить ISO и шум", "ISO could be lowered"),
                        explanation: explanation,
                        recommendation: recommendation,
                        suggestedExposure: better,
                        exposureChanges: changes,
                        cameraRecipe: cameraRecipe,
                        miniLesson: isBeginner ? t(
                            "ISO — это усиление сигнала матрицы, как громкость на радио: чем оно выше, тем больше «шума» (мелкого зерна) в тенях. Сначала всегда выгодно дать больше настоящего света (выдержка/диафрагма).",
                            "ISO amplifies the sensor signal like volume on a radio: higher ISO adds grain/noise. It's always cleaner to gather more real light first via shutter speed or aperture."
                        ) : nil,
                        gauge: isoGauge
                    )
                )
            } else if let shutter = metadata.exposureTimeSeconds,
                      let f = metadata.fNumber,
                      let maxAp = metadata.maxApertureFNumber,
                      f > maxAp + 0.5 {
                let targetF = ExposureMath.snapApertureClosest(
                    to: max(maxAp, 2.0),
                    minFNumber: max(maxAp, 2.0),
                    maxFNumber: f
                )
                let gainStops = 2.0 * log2(f / max(0.5, targetF))
                let targetISO = ExposureMath.snapISOClosest(to: max(100.0, Double(iso) / pow(2.0, gainStops)))
                if targetISO < iso {
                    let better = ExposureSetting(shutterSeconds: shutter, fNumber: targetF, iso: targetISO)
                    let severity: FindingSeverity = iso >= ceiling * 2 ? .warning : .tip
                    let curFStr = formatAperture(f)
                    let sugFStr = formatAperture(targetF)
                    let shutterStr = formatShutter(shutter)
                    let changes: [ExposureChangeRow] = isBeginner ? [
                        ExposureChangeRow(id: "shutter", parameter: t("Выдержка", "Shutter"), currentValue: shutterStr, suggestedValue: shutterStr, reason: t("без изменений", "unchanged"), didChange: false),
                        ExposureChangeRow(id: "aperture", parameter: t("Диафрагма", "Aperture"), currentValue: curFStr, suggestedValue: sugFStr, reason: t("шире — больше света", "wider — more light"), didChange: true),
                        ExposureChangeRow(id: "iso", parameter: "ISO", currentValue: "\(iso)", suggestedValue: "\(targetISO)", reason: t("ниже — меньше шума", "lower — less noise"), didChange: true)
                    ] : []
                    findings.append(
                        CoachFinding(
                            id: "iso.aperture_headroom",
                            category: .isoNoise,
                            severity: severity,
                            title: isBeginner
                                ? t("Объектив может впустить больше света", "Your lens can let in more light")
                                : t("Запас светосилы объектива", "Aperture headroom available"),
                            explanation: t(
                                "ISO \(iso) выше вашего рабочего порога (\(ceiling)), при этом объектив позволяет открыть диафрагму шире, чем \(curFStr).",
                                "ISO \(iso) is above your comfort limit (\(ceiling)), while your lens can open wider than \(curFStr)."
                            ),
                            recommendation: isBeginner
                                ? t(
                                    "Если не нужна резкость от края до края, откройте диафрагму до \(sugFStr).",
                                    "If you don't need deep front-to-back sharpness, open the aperture to \(sugFStr)."
                                )
                                : t(
                                    "Откройте диафрагму: \(shutterStr) · \(sugFStr) · ISO \(targetISO).",
                                    "Open aperture: \(shutterStr) · \(sugFStr) · ISO \(targetISO)."
                                ),
                            suggestedExposure: better,
                            exposureChanges: changes,
                            cameraRecipe: isBeginner ? t(
                                "Переключитесь в режим A (или Av) и покрутите колесо в сторону меньшего числа f/ (\(sugFStr)).",
                                "Switch to A (or Av) mode and turn the dial toward the smaller f-number (\(sugFStr))."
                            ) : nil,
                            miniLesson: isBeginner ? t(
                                "Чем меньше число после f/ (например, f/2 вместо f/5.6), тем шире «зрачок» объектива — он пропускает больше света, фон сильнее размывается, а ISO снижается.",
                                "A smaller f-number (like f/2 instead of f/5.6) means a wider lens opening — more light enters, backgrounds blur softly, and ISO drops."
                            ) : nil,
                            gauge: isoGauge
                        )
                    )
                }
            } else {
                findings.append(
                    CoachFinding(
                        id: "iso.justified",
                        category: .isoNoise,
                        severity: .tip,
                        title: isBeginner
                            ? t("Высокое ISO здесь оправдано", "High ISO was justified here")
                            : t("Высокое ISO оправдано светом", "High ISO justified by low light"),
                        explanation: isBeginner
                            ? t(
                                "Света было мало, а запаса по выдержке и диафрагме уже не осталось — поэтому ISO \(iso) было правильным выбором.",
                                "Light was low and shutter/aperture were already at their limits, so ISO \(iso) was the right call."
                            )
                            : t(
                                "ISO \(iso) выше порога \(ceiling), но запаса по выдержке и диафрагме не было.",
                                "ISO \(iso) exceeds \(ceiling), with no remaining shutter or aperture margin."
                            ),
                        recommendation: t(
                            "Всё сделано верно: резкий кадр с небольшим шумом всегда лучше смазанного «чистого» снимка.",
                            "Good call: a sharp photo with a little grain is always better than a blurry clean photo."
                        ),
                        miniLesson: isBeginner ? t(
                            "Цифровое зерно (шум) легко сгладить при обработке, а вот смаз от медленной выдержки исправить почти невозможно.",
                            "Digital noise is easy to soften later in editing, whereas motion blur from a slow shutter can rarely be fixed."
                        ) : nil,
                        gauge: isoGauge
                    )
                )
            }
        }

        // 3. Aperture: diffraction vs ultra-shallow DOF
        if let f = metadata.fNumber {
            let fStr = formatAperture(f)
            if f >= 16.0 {
                let isoAboveCeiling = (metadata.iso ?? 100) > profile.comfortableISOCeiling
                let severity: FindingSeverity = (f >= 18.0 || isoAboveCeiling) ? .warning : .tip
                findings.append(
                    CoachFinding(
                        id: "aperture.diffraction",
                        category: .apertureDOF,
                        severity: severity,
                        title: isBeginner
                            ? t("Слишком узкая диафрагма (\(fStr))", "Very narrow aperture (\(fStr))")
                            : t("Дифракция на \(fStr)", "Diffraction at \(fStr)"),
                        explanation: isBeginner
                            ? t(
                                "На \(fStr) отверстие в объективе совсем крошечное — картинка слегка теряет чёткость, а света проходит мало.",
                                "At \(fStr), the lens opening is tiny — fine detail softens slightly and very little light gets in."
                            )
                            : t(
                                "На \(fStr) микрорезкость падает из-за дифракции, а камере приходится удлинять выдержку или задирать ISO.",
                                "At \(fStr), micro-sharpness softens from diffraction and forces slower shutter or higher ISO."
                            ),
                        recommendation: t(
                            "Для пейзажа и архитектуры обычно лучше всего подходит f/8–f/11.",
                            "For landscapes and architecture, f/8–f/11 usually gives the sharpest overall results."
                        ),
                        cameraRecipe: isBeginner ? t(
                            "В режиме A (Av) поставьте f/8 — и весь пейзаж будет резким, и шума станет меньше.",
                            "In A (Av) mode, try f/8 — the whole scene stays sharp while letting in more light."
                        ) : nil,
                        miniLesson: isBeginner ? t(
                            "Это явление называют дифракцией: проходя через очень узкую дырочку, свет слегка рассеивается и мелкие детали (листья, трава, кирпичи) становятся мягче.",
                            "This is called diffraction: light passing through a pinhole scatters slightly, softening fine textures like leaves, grass, and brickwork."
                        ) : nil
                    )
                )
            } else if f <= 1.8 {
                let faceConfirmedSharp = vision?.primaryFace?.sharpnessLevel == .sharp
                if !faceConfirmedSharp {
                    findings.append(
                        CoachFinding(
                            id: "aperture.shallow_dof",
                            category: .apertureDOF,
                            severity: .tip,
                            title: isBeginner
                                ? t("Очень узкая зона резкости (\(fStr))", "Razor-thin focus zone (\(fStr))")
                                : t("Очень тонкая ГРИП на \(fStr)", "Very shallow DOF at \(fStr)"),
                            explanation: isBeginner
                                ? t(
                                    "На \(fStr) фон красиво размывается, но в фокусе помещается всего пара сантиметров — легко слегка промахнуться мимо глаз.",
                                    "At \(fStr), backgrounds melt nicely, but only an inch or two stays sharp — it's easy to miss the eyes."
                                )
                                : t(
                                    "На \(fStr) глубина резкости минимальна — высок риск промаха мимо глаз или второго человека.",
                                    "Depth of field at \(fStr) is minimal — easy to miss eyes or a second subject."
                                ),
                            recommendation: t(
                                "Проверьте фокус на 100% (клавиша Z или F). Для двух людей надёжнее f/2.2–f/2.8.",
                                "Check focus at 100% (Z or F). For couples or groups, f/2.2–f/2.8 is much safer."
                            ),
                            miniLesson: isBeginner ? t(
                                "Чем меньше число f/, тем сильнее размытие фона и тоньше «слой» резкости. На групповом фото на f/1.4 ближний человек может быть чётким, а сосед — уже чуть размыт.",
                                "Smaller f-numbers create more blur and a thinner sharp slice. On f/1.4, one person may be sharp while someone slightly behind is already soft."
                            ) : nil
                        )
                    )
                }
            }
        }

        // 4. Highlight clipping
        if let histogram {
            let hiPct = histogram.highlightClippingPercent
            if hiPct >= 1.2 {
                let severity: FindingSeverity = hiPct >= 4.0 ? .critical : .warning
                let hiStr = String(format: "%.1f%%", hiPct)
                let evBias = metadata.exposureBiasEV ?? 0
                let recommendation: String
                if evBias > 0.15 {
                    let evStr = metadata.formattedExposureBias ?? ""
                    recommendation = isBeginner
                        ? t(
                            "Вы добавили яркость (\(evStr)), поэтому света засветились. Уберите её в 0 или -0.3…-0.7 EV. Нажмите J для проверки.",
                            "Positive brightness adjustment (\(evStr)) pushed highlights too far. Return to 0 or -0.3…-0.7 EV. Press J to inspect."
                        )
                        : t(
                            "Убрав положительную коррекцию (\(evStr)) в 0 или -0.3…-0.7 EV, вы сохранили бы детали в светах. Нажмите J.",
                            "Dialing back \(evStr) to 0 or -0.3…-0.7 EV would preserve highlights. Press J."
                        )
                } else {
                    recommendation = isBeginner
                        ? t(
                            "В ярком свете сделайте кадр чуть темнее (-0.3…-0.7 EV). Нажмите J, чтобы увидеть красную «зебру» пересветов.",
                            "In bright light, dial exposure slightly darker (-0.3…-0.7 EV). Press J to see red clipping zebra."
                        )
                        : t(
                            "Уведите экспокоррекцию в -0.3…-0.7 EV или включите замер по светам. Нажмите J для «зебры».",
                            "Use -0.3…-0.7 EV or highlight-weighted metering. Press J for zebra."
                        )
                }

                let gauge = CoachGauge(
                    leftLabel: t("Детали целы", "Safe"),
                    rightLabel: t("Выжженный белый", "Blown white"),
                    currentLabel: hiStr,
                    targetLabel: "< 1.2%",
                    currentPosition: min(0.96, max(0.36, 0.30 + (hiPct / 8.0) * 0.65)),
                    targetPosition: 0.30,
                    direction: .lowerIsBetter
                )

                findings.append(
                    CoachFinding(
                        id: "histogram.highlights",
                        category: .highlightClipping,
                        severity: severity,
                        title: isBeginner
                            ? t("Засвечены белые участки (\(hiStr))", "Bright areas are blown out (\(hiStr))")
                            : (severity == .critical
                                ? t("Сильные пересветы (\(hiStr))", "Severe highlight clipping (\(hiStr))")
                                : t("Заметные пересветы (\(hiStr))", "Noticeable highlight clipping (\(hiStr))")),
                        explanation: isBeginner
                            ? t(
                                "Небо, лицо или блики ушли в чистый белый — там больше нет фактуры, и её не вернуть при обработке.",
                                "Sky, skin, or bright reflections hit pure white — texture there is lost and can't be recovered in editing."
                            )
                            : t(
                                "Часть светов ушла в клиппинг (чистый белый) — восстановление деталей ограничено, особенно в JPEG.",
                                "Part of the highlights clipped to pure white — recovery is limited, especially in JPEG."
                            ),
                        recommendation: recommendation,
                        cameraRecipe: isBeginner ? t(
                            "Покрутите колесо «+/-» (экспокоррекция) чуть в минус (-0.5) и снимите дубль — осветлить тени потом намного проще.",
                            "Turn the +/- exposure compensation dial slightly negative (-0.5) and reshoot — brightening shadows later is much easier."
                        ) : nil,
                        miniLesson: isBeginner ? t(
                            "В цифровой фотографии пересвет — потеря информации: пиксель просто записался как «максимально белый». Поэтому безопаснее снять чуть темнее, чем пересветить.",
                            "In digital photography, blown highlights mean lost data: pixels max out at pure white. Shooting slightly darker is much safer than overexposing."
                        ) : nil,
                        gauge: gauge
                    )
                )
            }

            // 5. Shadow clipping, underexposure & flat contrast
            let shPct = histogram.shadowClippingPercent
            if shPct >= 6.0 {
                let evBias = metadata.exposureBiasEV ?? 0
                let severity: FindingSeverity = (shPct >= 14.0 || evBias <= -0.7) ? .warning : .tip
                let shStr = String(format: "%.1f%%", shPct)
                let recommendation: String
                if evBias < -0.15 && hiPct < 0.2 {
                    let evStr = metadata.formattedExposureBias ?? ""
                    recommendation = t(
                        "При \(evStr) в светах ещё остался запас — можно было вернуть коррекцию ближе к 0 EV. Нажмите J для проверки синей «зебры».",
                        "At \(evStr) highlights still had headroom — you could move exposure closer to 0 EV. Press J for blue zebra."
                    )
                } else {
                    recommendation = t(
                        "Если это не задуманный силуэт, попробуйте +0.3…+0.7 EV (при этом следите за пересветами). Нажмите J для проверки теней.",
                        "Unless this is an intentional silhouette, try +0.3…+0.7 EV (watch highlights). Press J to check shadows."
                    )
                }

                let gauge = CoachGauge(
                    leftLabel: t("Детали целы", "Safe"),
                    rightLabel: t("Глубокий чёрный", "Crushed black"),
                    currentLabel: shStr,
                    targetLabel: "< 6%",
                    currentPosition: min(0.96, max(0.40, 0.35 + (shPct / 25.0) * 0.60)),
                    targetPosition: 0.35,
                    direction: .lowerIsBetter
                )

                findings.append(
                    CoachFinding(
                        id: "histogram.shadows",
                        category: .shadowClipping,
                        severity: severity,
                        title: isBeginner
                            ? t("Слишком тёмные тени (\(shStr))", "Very dark shadows (\(shStr))")
                            : t("Провалы в тенях (\(shStr))", "Crushed shadows (\(shStr))"),
                        explanation: isBeginner
                            ? t(
                                "Большой участок кадра стал почти чёрным — детали в одежде, волосах или тёмном фоне потерялись.",
                                "A large area fell to near black — detail in dark clothing, hair, or background is lost."
                            )
                            : t(
                                "Значительная часть кадра потеряла детали в тёмных участках и ушла в почти чистый чёрный.",
                                "A substantial portion of the frame lost shadow detail into near-black clipping."
                            ),
                        recommendation: recommendation,
                        cameraRecipe: isBeginner ? t(
                            "Если передний план слишком тёмный, сдвиньте колесо «+/-» на +0.5 EV или поверните объект чуть к свету.",
                            "If the subject is too dark, turn +/- compensation to +0.5 EV or turn the subject slightly toward light."
                        ) : nil,
                        miniLesson: isBeginner ? t(
                            "Иногда тёмные тени — отличный художественный приём (силуэт на закате, мрачный портрет). Совет важен только если объект должен быть хорошо виден.",
                            "Deep shadows can be a great creative choice (sunset silhouettes, moody portraits). Only fix them if you want detail visible there."
                        ) : nil,
                        gauge: gauge
                    )
                )
            } else if histogram.meanLuminance < 0.18 && hiPct < 0.1 {
                let severity: FindingSeverity = histogram.meanLuminance < 0.12 ? .warning : .tip
                findings.append(
                    CoachFinding(
                        id: "exposure.underexposed",
                        category: .exposureBalance,
                        severity: severity,
                        title: t("Кадр заметно недоэкспонирован", "Photo is noticeably underexposed"),
                        explanation: isBeginner
                            ? t(
                                "Снимок получился слишком тёмным, хотя ярких пересветов нет. Так бывает, когда камера «пугается» яркого неба или снега и темнит всё фото.",
                                "The photo came out quite dark even though no highlights are blown. Cameras often do this around bright skies or snow."
                            )
                            : t(
                                "Общая яркость низкая при полном запасе в светах — вероятна ошибка матричного замера.",
                                "Overall brightness is low with full highlight headroom — likely metering fooled by bright background."
                            ),
                        recommendation: t(
                            "В таких сценах добавьте +0.5…+1.0 EV — снимок станет светлее и чище по шуму в тенях.",
                            "Add +0.5…+1.0 EV in bright-background scenes for cleaner, brighter shadows."
                        ),
                        cameraRecipe: isBeginner ? t(
                            "Колесо «+/-» в плюс (+0.7 EV) особенно часто нужно зимой на снегу и на фоне яркого неба.",
                            "Dialing +/- positive (+0.7 EV) is especially helpful on snow or against bright skies."
                        ) : nil
                    )
                )
            } else if histogram.dynamicRangeSpread < 0.26 && hiPct < 0.5 && shPct < 1.0 {
                findings.append(
                    CoachFinding(
                        id: "exposure.low_contrast",
                        category: .exposureBalance,
                        severity: .tip,
                        title: t("Плоский контраст (узкая гистограмма)", "Flat contrast (narrow histogram)"),
                        explanation: t(
                            "Большинство тонов сжато в узком диапазоне — типично для пасмурного неба, дымки или контровой засветки объектива.",
                            "Most tones sit in a narrow band — typical of overcast skies, haze, or lens flare."
                        ),
                        recommendation: t(
                            "Добавьте немного контраста при обработке, а при съёмке ищите более выразительный направленный свет.",
                            "Add gentle contrast during editing, or look for directional light when shooting."
                        )
                    )
                )
            }
        }

        // 6. Apple Vision — Subject / Face Sharpness (ignoring bokeh background)
        if let primary = vision?.primarySubject, primary.sharpnessLevel == .soft {
            let subjectLabel = primary.kind == .face
                ? t("на лице", "on face")
                : t("на главном объекте", "on main subject")
            if hasShutterShakeWarning {
                findings.append(
                    CoachFinding(
                        id: "vision.subject_blur_shake",
                        category: .subjectSharpness,
                        severity: .critical,
                        title: t("Подтверждённый смаз \(subjectLabel)", "Confirmed blur \(subjectLabel)"),
                        explanation: t(
                            "Детализация \(subjectLabel) заметно снижена (оценка резкости \(Int((primary.sharpnessScore * 100).rounded()))%), что напрямую совпадает с длинной выдержкой.",
                            "Detail \(subjectLabel) is soft (sharpness score \(Int((primary.sharpnessScore * 100).rounded()))%), matching the slow shutter warning."
                        ),
                        recommendation: t(
                            "Укоротите выдержку до безопасного значения и проверьте кадр на 100% (клавиша F).",
                            "Use a faster shutter speed next time and inspect at 100% (key F)."
                        )
                    )
                )
            } else if primary.kind == .face, let f = metadata.fNumber, f <= 2.0 {
                let fStr = formatAperture(f)
                findings.append(
                    CoachFinding(
                        id: "vision.face_soft_shallow_dof",
                        category: .subjectSharpness,
                        severity: .warning,
                        title: t("Мягкий фокус на лице (\(fStr))", "Soft focus on face (\(fStr))"),
                        explanation: t(
                            "На сверхширокой диафрагме \(fStr) очень тонкая зона резкости — фокус мог сместиться чуть вперёд или назад от глаз.",
                            "At \(fStr), the sharp zone is very thin — focus may have landed slightly in front of or behind the eyes."
                        ),
                        recommendation: t(
                            "Проверьте глаза на 100% (клавиша F). В похожем сюжете используйте автофокус по глазам (Eye-AF) или прикройте диафрагму до f/2.2–f/2.8.",
                            "Inspect eyes at 100% (F). Try Eye-AF or stop down slightly to f/2.2–f/2.8."
                        )
                    )
                )
            } else {
                findings.append(
                    CoachFinding(
                        id: "vision.subject_soft",
                        category: .subjectSharpness,
                        severity: .warning,
                        title: t("Пониженная резкость \(subjectLabel)", "Soft sharpness \(subjectLabel)"),
                        explanation: t(
                            "Анализ Apple Vision показывает невысокую резкость \(subjectLabel) (оценка \(Int((primary.sharpnessScore * 100).rounded()))%). Возможно, промах автофокуса или движение.",
                            "Apple Vision measured low sharpness \(subjectLabel) (score \(Int((primary.sharpnessScore * 100).rounded()))%). Could be missed focus or movement."
                        ),
                        recommendation: t(
                            "Увеличьте объект на 100% (клавиша F) или включите рамки (V) для визуальной проверки.",
                            "Zoom to 100% on the subject (F) or toggle boxes (V) to check visually."
                        )
                    )
                )
            }
        }

        // 7. Apple Vision — Tilted Horizon
        if let vision, vision.hasSignificantHorizonTilt, let angle = vision.horizonAngleDegrees {
            let absAngle = abs(angle)
            let angleStr = String(format: "%.1f°", absAngle)
            let direction = angle > 0 ? t("вправо", "right") : t("влево", "left")
            let severity: FindingSeverity = absAngle >= 2.5 ? .warning : .tip
            findings.append(
                CoachFinding(
                    id: "vision.horizon_tilt",
                    category: .horizonTilt,
                    severity: severity,
                    title: t("Горизонт завален на \(angleStr) \(direction)", "Horizon tilted \(angleStr) \(direction)"),
                    explanation: t(
                        "Apple Vision определил наклон линии горизонта на \(angleStr) (уверенность \(Int((vision.horizonConfidence * 100).rounded()))%).",
                        "Apple Vision detected a \(angleStr) horizon tilt (confidence \(Int((vision.horizonConfidence * 100).rounded()))%)."
                    ),
                    recommendation: t(
                        "Включите сетку (G) или линию горизонта (V). В редакторе легко выровнять кадр на \(angleStr).",
                        "Toggle grid (G) or horizon line (V). Easy to straighten by \(angleStr) in an editor."
                    ),
                    cameraRecipe: isBeginner ? t(
                        "Включите электронный уровень и сетку на экране камеры — привычка выравнивать кадр при съёмке экономит много времени.",
                        "Enable the electronic level and grid on your camera screen to keep horizons level while shooting."
                    ) : nil
                )
            )
        }

        // 8. Apple Vision — Smart Composition Checks
        if let vision {
            var hasEdgeClip = false
            var hasCompositionFinding = false

            // 8a. Edge-clipped face or top-edge-clipped human body
            if let clippedFace = vision.subjects.first(where: { subject in
                guard subject.kind == .face else { return false }
                let box = subject.boundingBox
                guard box.area >= 0.006 && box.area < 0.38 else { return false }
                return box.x < 0.015
                    || (box.x + box.width) > 0.985
                    || box.y < 0.015
                    || (box.y + box.height) > 0.985
            }) {
                hasEdgeClip = true
                hasCompositionFinding = true
                let box = clippedFace.boundingBox
                var clippedSides: [String] = []
                if box.y < 0.015 { clippedSides.append(t("сверху", "top")) }
                if (box.y + box.height) > 0.985 { clippedSides.append(t("снизу", "bottom")) }
                if box.x < 0.015 { clippedSides.append(t("слева", "left")) }
                if (box.x + box.width) > 0.985 { clippedSides.append(t("справа", "right")) }
                let sidesText = clippedSides.joined(separator: ", ")

                findings.append(
                    CoachFinding(
                        id: "composition.edge_clip",
                        category: .composition,
                        severity: .warning,
                        title: t(
                            "Лицо обрезано краем кадра (\(sidesText))",
                            "Face is clipped by the frame edge (\(sidesText))"
                        ),
                        explanation: isBeginner
                            ? t(
                                "Когда край кадра режет лицо или голову, снимок выглядит случайным и тесным.",
                                "When the frame edge cuts into a face or head, the photo feels cramped and accidental."
                            )
                            : t(
                                "Рамка лица касается границы кадра (\(sidesText)).",
                                "Face bounding box touches the frame boundary (\(sidesText))."
                            ),
                        recommendation: t(
                            "При съёмке сделайте полшага назад или чуть уменьшите зум, оставив небольшой запас воздуха по краям (включите сетку G).",
                            "Step back slightly or zoom out to leave breathing room around the edges (toggle grid G)."
                        ),
                        cameraRecipe: isBeginner ? t(
                            "Перед нажатием кнопки быстро обведите взглядом все 4 края экрана камеры — нет ли там «обрезанных» голов и рук.",
                            "Before pressing the shutter, glance around all 4 edges of the screen to make sure heads and hands aren't cut off."
                        ) : nil,
                        miniLesson: isBeginner ? t(
                            "Если нужно сделать крупный портрет, смело обрезайте верх макушки только намеренно (ближе к бровям), а не «по касательной» к краю — случайное касание края всегда напрягает глаз.",
                            "Tight portraits work when cropping intentionally (e.g., mid-forehead). Barely touching or grazing the edge creates visual tension."
                        ) : nil
                    )
                )
            } else if vision.humanBodyRects.contains(where: { rect in
                rect.area >= 0.04 && rect.area < 0.65 && rect.height < 0.85 && rect.y < 0.012
            }) {
                hasEdgeClip = true
                hasCompositionFinding = true
                findings.append(
                    CoachFinding(
                        id: "composition.edge_clip",
                        category: .composition,
                        severity: .warning,
                        title: t(
                            "Голова человека упирается в верхний край кадра",
                            "Person's head touches the top frame edge"
                        ),
                        explanation: isBeginner
                            ? t(
                                "Фигура человека слишком близко к верхней границе — сверху не осталось воздуха.",
                                "The subject sits right against the top border with no breathing room above."
                            )
                            : t(
                                "Область тела касается верхней границы кадра (`y < 1.2%`).",
                                "Detected human body touches the top frame edge (`y < 1.2%`)."
                            ),
                        recommendation: t(
                            "Оставьте над головой немного свободного пространства и сверьте линию глаз по сетке третей (G).",
                            "Leave a small margin above the head and align the eyes near the upper thirds line (G)."
                        ),
                        cameraRecipe: isBeginner ? t(
                            "Чуть поднимите камеру вверх или отойдите на полшага назад.",
                            "Tilt the camera slightly upward or take half a step back."
                        ) : nil
                    )
                )
            }

            // 8b. Lead room (gaze room) using face yaw
            if let face = vision.primaryFace,
               face.boundingBox.area >= 0.012,
               let yaw = face.yawDegrees,
               abs(yaw) >= 18.0 {
                let box = face.boundingBox
                let lookingRight = yaw >= 18.0
                let frontSpace = lookingRight ? (1.0 - (box.x + box.width)) : box.x
                let backSpace = lookingRight ? box.x : (1.0 - (box.x + box.width))

                if frontSpace < 0.14 && backSpace > frontSpace * 1.8 {
                    hasCompositionFinding = true
                    let severity: FindingSeverity = frontSpace < 0.07 ? .warning : .tip
                    let direction = lookingRight ? t("вправо", "right") : t("влево", "left")
                    let frontPct = Int((frontSpace * 100).rounded())
                    let backPct = Int((backSpace * 100).rounded())

                    findings.append(
                        CoachFinding(
                            id: "composition.lead_room",
                            category: .composition,
                            severity: severity,
                            title: t(
                                "Мало пространства по направлению взгляда",
                                "Tight lead room in front of gaze"
                            ),
                            explanation: isBeginner
                                ? t(
                                    "Человек смотрит \(direction), но в ту сторону осталось мало места (\(frontPct)%), а за спиной — \(backPct)%.",
                                    "The subject is looking \(direction), leaving tight space ahead (\(frontPct)%) and lots behind (\(backPct)%)."
                                )
                                : t(
                                    "Поворот головы \(Int(abs(yaw).rounded()))° \(direction): запас впереди \(frontPct)%, сзади \(backPct)%.",
                                    "Head yaw \(Int(abs(yaw).rounded()))° \(direction): front margin \(frontPct)%, back margin \(backPct)%."
                                ),
                            recommendation: t(
                                "Включите сетку (G) и сместите человека так, чтобы перед взглядом оставалось больше свободного места.",
                                "Toggle the grid (G) and shift the subject to leave more open space ahead of their gaze."
                            ),
                            miniLesson: isBeginner ? t(
                                "Правило «пространства для взгляда» (lead room): зрителю комфортнее, когда перед лицом или движущимся объектом больше воздуха, чем за ним.",
                                "Lead room (gaze room): viewers naturally follow where a person looks, so extra space ahead of the face feels balanced and open."
                            ) : nil
                        )
                    )
                }
            }

            // 8c. Headroom check (tight or excessive empty space above head)
            if !hasEdgeClip,
               let face = vision.primaryFace,
               face.boundingBox.area >= 0.015 && face.boundingBox.area <= 0.30 {
                let box = face.boundingBox
                if box.y < 0.05 && (box.y + box.height) < 0.72 {
                    hasCompositionFinding = true
                    findings.append(
                        CoachFinding(
                            id: "composition.headroom",
                            category: .composition,
                            severity: .tip,
                            title: t("Мало «воздуха» над головой", "Tight headroom above the head"),
                            explanation: isBeginner
                                ? t(
                                    "Лицо находится очень близко к верхнему краю (отступ \(Int((box.y * 100).rounded()))%) — сверху тесно.",
                                    "The face sits very close to the top border (\(Int((box.y * 100).rounded()))% margin), making the frame feel tight."
                                )
                                : t(
                                    "Верхний отступ над лицом \(Int((box.y * 100).rounded()))% при высоте кадра с запасом снизу.",
                                    "Top margin above face is \(Int((box.y * 100).rounded()))% with extra space below."
                                ),
                            recommendation: t(
                                "Включите сетку третей (G) и оставьте чуть больше воздуха над головой при съёмке.",
                                "Toggle the rule-of-thirds grid (G) and leave slightly more breathing room above the head."
                            )
                        )
                    )
                } else if vision.subjects.count == 1 && box.y > 0.44 && box.height >= 0.12 {
                    hasCompositionFinding = true
                    findings.append(
                        CoachFinding(
                            id: "composition.headroom",
                            category: .composition,
                            severity: .tip,
                            title: t("Много пустого места над головой", "Too much empty headroom"),
                            explanation: isBeginner
                                ? t(
                                    "Сверху пустует \(Int((box.y * 100).rounded()))% кадра — лицо «провалилось» вниз.",
                                    "The top \(Int((box.y * 100).rounded()))% of the frame is empty above the face, pushing the subject low."
                                )
                                : t(
                                    "Верхний отступ \(Int((box.y * 100).rounded()))% — избыточный headroom.",
                                    "Top margin is \(Int((box.y * 100).rounded()))% — excessive headroom."
                                ),
                            recommendation: t(
                                "Обычно портрет выглядит сильнее, когда глаза ближе к верхней линии сетки третей (G). Попробуйте подрезать верх в редакторе (E).",
                                "Portraits usually feel stronger with eyes near the upper thirds line (G). Try cropping the top slightly in Edit Mode (E)."
                            )
                        )
                    )
                }
            }

            // 8d. Dead-center bullseye framing tip
            if !hasCompositionFinding,
               vision.subjects.count == 1,
               let primary = vision.primarySubject,
               (0.02...0.22).contains(primary.boundingBox.area),
               abs(primary.boundingBox.centerX - 0.5) < 0.055,
               abs(primary.boundingBox.centerY - 0.5) < 0.055 {
                findings.append(
                    CoachFinding(
                        id: "composition.dead_center",
                        category: .composition,
                        severity: .tip,
                        title: t(
                            "Объект строго по центру — сравните с правилом третей",
                            "Subject is dead-center — try comparing with rule of thirds"
                        ),
                        explanation: isBeginner
                            ? t(
                                "Центральная композиция отлично работает для симметрии, но часто кадр становится живее, если немного сместить объект к сетке третей.",
                                "Centered framing is great for symmetry, though shifting the subject slightly toward a thirds line often adds energy."
                            )
                            : t(
                                "Центр объекта в пределах 5.5% от геометрического центра кадра.",
                                "Subject center lies within 5.5% of the geometric center."
                            ),
                        recommendation: t(
                            "Включите сетку (G) и прикиньте, станет ли кадр интереснее со смещением на пересечение линий третей.",
                            "Toggle the grid (G) and consider whether placing the subject on a thirds intersection strengthens the frame."
                        )
                    )
                )
            }
        }

        let sortedFindings = findings.sorted { lhs, rhs in
            if lhs.severity != rhs.severity {
                return lhs.severity > rhs.severity
            }
            return lhs.category.rawValue < rhs.category.rawValue
        }

        let overallSeverity = sortedFindings.map(\.severity).max() ?? .good
        let actionableCount = sortedFindings.filter { $0.severity >= .warning }.count

        let summaryHeadline: String
        if actionableCount == 0 {
            summaryHeadline = t("Грубых ошибок по экспозиции не найдено", "No major exposure issues found")
        } else if overallSeverity == .critical {
            summaryHeadline = t("Найдены серьёзные ошибки (\(actionableCount))", "Critical issues found (\(actionableCount))")
        } else {
            summaryHeadline = t("Есть рекомендации (\(actionableCount))", "Recommendations (\(actionableCount))")
        }

        return PhotoCoachReport(
            findings: sortedFindings,
            overallSeverity: overallSeverity,
            effectiveGenre: effectiveGenre,
            safeShutterThresholdSeconds: metadata.exposureTimeSeconds != nil ? safeShutter : nil,
            summaryHeadline: summaryHeadline,
            hasMetadata: metadata.hasShootingMetadata
        )
    }

    private static func resolveEffectiveGenre(
        requested: SceneGenre,
        metadata: PhotoMetadata,
        profile: CameraProfile
    ) -> SceneGenre {
        if requested != .auto {
            return requested
        }
        switch metadata.exposureProgram {
        case .action:
            return .motion
        case .portrait:
            return .portrait
        case .landscape:
            return .staticScene
        default:
            break
        }
        if let eqFocal = profile.effectiveFocalLength35mm(for: metadata),
           let f = metadata.fNumber,
           (50.0...150.0).contains(eqFocal),
           f <= 2.8 {
            return .portrait
        }
        return .auto
    }
}
