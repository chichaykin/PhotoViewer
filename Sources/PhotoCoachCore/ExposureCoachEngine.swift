import Foundation

public struct ExposureCoachEngine: PhotoAnalyzerProtocol, Sendable {
    public init() {}

    public func analyze(
        metadata: PhotoMetadata,
        histogram: HistogramData?,
        vision: VisionAnalysisResult?,
        profile: CameraProfile,
        genre: SceneGenre
    ) -> PhotoCoachReport {
        let effectiveGenre = Self.resolveEffectiveGenre(requested: genre, metadata: metadata, profile: profile)

        let hasAnyData = metadata.hasShootingMetadata || histogram != nil || vision != nil
        guard hasAnyData else {
            return PhotoCoachReport(
                findings: [],
                overallSeverity: .good,
                effectiveGenre: effectiveGenre,
                safeShutterThresholdSeconds: nil,
                summaryHeadline: "Нет данных для анализа",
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
        var findings: [CoachFinding] = []
        var hasShutterShakeWarning = false

        // 1. Shutter speed & shake / motion risk
        if let shutter = metadata.exposureTimeSeconds, shutter > 0 {
            let currentShutterStr = metadata.formattedShutterSpeed ?? "—"
            let safeShutterStr = PhotoMetadata(exposureTimeSeconds: safeShutter).formattedShutterSpeed ?? "—"
            let eqFocalInt = Int(eqFocal.rounded())

            if shutter >= 1.0 && (metadata.iso ?? 100) <= 200 && (metadata.fNumber ?? 8.0) >= 8.0
                && (effectiveGenre == .staticScene || effectiveGenre == .auto) {
                findings.append(
                    CoachFinding(
                        id: "shutter.tripod",
                        category: .shutterShake,
                        severity: .tip,
                        title: "Длинная выдержка — похоже на штатив",
                        explanation: "Выдержка \(currentShutterStr) при низком ISO и закрытой диафрагме отлична для съёмки со штатива (вода, ночной город, светографика).",
                        recommendation: "Если кадр снимался с рук, обязательно укоротите выдержку минимум до \(safeShutterStr) — иначе неизбежен смаз."
                    )
                )
            } else if shutter > safeShutter * 1.15 {
                hasShutterShakeWarning = true
                let stopsSlow = log2(shutter / safeShutter)
                let severity: FindingSeverity = stopsSlow >= 1.5 ? .critical : .warning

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

                let stabNote: String
                if profile.hasStabilization && (effectiveGenre == .portrait || effectiveGenre == .motion) {
                    stabNote = " Стабилизатор гасит дрожание рук, но не замораживает движение объекта."
                } else {
                    stabNote = ""
                }

                let title = severity == .critical ? "Высокий риск смаза" : "Длинная выдержка для этого сюжета"
                let explanation = "Выдержка \(currentShutterStr) на экв. \(eqFocalInt) мм длиннее безопасного порога \(safeShutterStr) примерно на \(String(format: "%.1f", stopsSlow)) стопа.\(stabNote)"
                let recommendation: String
                if let suggested {
                    recommendation = "Поставьте более короткую выдержку с той же яркостью: \(suggested.formattedSummary)."
                } else {
                    recommendation = "Укоротите выдержку до \(safeShutterStr) или короче, компенсировав свет открытием диафрагмы или ростом ISO."
                }

                findings.append(
                    CoachFinding(
                        id: "shutter.slow",
                        category: .shutterShake,
                        severity: severity,
                        title: title,
                        explanation: explanation,
                        recommendation: recommendation,
                        suggestedExposure: suggested
                    )
                )
            }
        }

        // 2. High ISO & suboptimal exposure pair
        if let iso = metadata.iso, iso > profile.comfortableISOCeiling, !hasShutterShakeWarning {
            let ceiling = profile.comfortableISOCeiling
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
                let curShutter = metadata.formattedShutterSpeed ?? "—"
                let curAperture = metadata.formattedAperture ?? "—"
                let reasons: [String] = [
                    better.shutterSeconds > shutter * 1.15 ? "выдержка \(curShutter) была избыточно короткой" : nil,
                    better.fNumber < f - 0.15 ? "диафрагма \(curAperture) была заметно прикрыта" : nil
                ].compactMap { $0 }
                let reasonText = reasons.isEmpty ? "был запас экспозиции" : reasons.joined(separator: " и ")

                findings.append(
                    CoachFinding(
                        id: "iso.suboptimal",
                        category: .isoNoise,
                        severity: severity,
                        title: "Можно было снизить ISO и шум",
                        explanation: "ISO \(iso) превышает ваш комфортный потолок (\(ceiling)), хотя \(reasonText).",
                        recommendation: "Тот же кадр по яркости можно было снять чище: \(better.formattedSummary).",
                        suggestedExposure: better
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
                    findings.append(
                        CoachFinding(
                            id: "iso.aperture_headroom",
                            category: .isoNoise,
                            severity: severity,
                            title: "Запас светосилы объектива",
                            explanation: "ISO \(iso) выше вашего рабочего порога (\(ceiling)), при этом объектив позволяет открыть диафрагму шире, чем \(metadata.formattedAperture ?? "—").",
                            recommendation: "Если не нужна большая глубина резкости, откройте диафрагму: \(better.formattedSummary).",
                            suggestedExposure: better
                        )
                    )
                }
            } else {
                findings.append(
                    CoachFinding(
                        id: "iso.justified",
                        category: .isoNoise,
                        severity: .tip,
                        title: "Высокое ISO оправдано светом",
                        explanation: "ISO \(iso) выше порога \(ceiling), но запаса по выдержке и диафрагме для этого сюжета практически не было.",
                        recommendation: "Всё сделано верно: резкий кадр с небольшим шумом всегда лучше смазанного «чистого» снимка."
                    )
                )
            }
        }

        // 3. Aperture: diffraction vs ultra-shallow DOF
        if let f = metadata.fNumber {
            let fStr = metadata.formattedAperture ?? "—"
            if f >= 16.0 {
                let isoAboveCeiling = (metadata.iso ?? 100) > profile.comfortableISOCeiling
                let severity: FindingSeverity = (f >= 18.0 || isoAboveCeiling) ? .warning : .tip
                findings.append(
                    CoachFinding(
                        id: "aperture.diffraction",
                        category: .apertureDOF,
                        severity: severity,
                        title: "Дифракция на \(fStr)",
                        explanation: "На очень закрытых диафрагмах (f/16–f/22) общая микрорезкость начинает снижаться из-за дифракции, а камере приходится удлинять выдержку или задирать ISO.",
                        recommendation: "Для пейзажа и архитектуры оптимальный баланс резкости и глубины обычно находится на f/8–f/11."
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
                            title: "Очень тонкая ГРИП на \(fStr)",
                            explanation: "На сверхсветосильной диафрагме в зоне резкости помещается всего пара сантиметров — легко промахнуться мимо глаз или потерять резкость на втором человеке.",
                            recommendation: "Проверьте фокус на 100% (клавиша Z или F). Для парных или репортажных портретов надёжнее f/2.2–f/2.8."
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
                    recommendation = "Убрав положительную коррекцию (\(evStr)) в 0 или -0.3…-0.7 EV, вы сохранили бы детали в светах. Нажмите J, чтобы увидеть «зебру»."
                } else {
                    recommendation = "В подобном свете лучше увести экспокоррекцию в -0.3…-0.7 EV (или использовать замер по светам). Нажмите J, чтобы увидеть пересветы на фото."
                }
                findings.append(
                    CoachFinding(
                        id: "histogram.highlights",
                        category: .highlightClipping,
                        severity: severity,
                        title: severity == .critical ? "Сильные пересветы (\(hiStr))" : "Заметные пересветы (\(hiStr))",
                        explanation: "Часть светлых участков ушла в чистый белый — восстановить фактуру в этих зонах сложно или невозможно (особенно в JPEG).",
                        recommendation: recommendation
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
                    recommendation = "При \(evStr) в светах ещё остался запас — можно было вернуть коррекцию ближе к 0 EV. Нажмите J для просмотра синей «зебры»."
                } else {
                    recommendation = "Если это не задуманный силуэт, попробуйте +0.3…+0.7 EV (при этом следите за пересветами). Нажмите J для проверки теней."
                }
                findings.append(
                    CoachFinding(
                        id: "histogram.shadows",
                        category: .shadowClipping,
                        severity: severity,
                        title: "Провалы в тенях (\(shStr))",
                        explanation: "Значительная часть кадра потеряла детали в тёмных участках и ушла в почти чистый чёрный.",
                        recommendation: recommendation
                    )
                )
            } else if histogram.meanLuminance < 0.18 && hiPct < 0.1 {
                let severity: FindingSeverity = histogram.meanLuminance < 0.12 ? .warning : .tip
                findings.append(
                    CoachFinding(
                        id: "exposure.underexposed",
                        category: .exposureBalance,
                        severity: severity,
                        title: "Кадр заметно недоэкспонирован",
                        explanation: "Общая яркость низкая, а в светах есть полный запас. Часто так бывает, когда матричный замер ориентируется на яркое небо или снег.",
                        recommendation: "В таких сценах добавьте экспокоррекцию +0.5…+1.0 EV — снимок станет светлее и чище по шуму в тенях."
                    )
                )
            } else if histogram.dynamicRangeSpread < 0.26 && hiPct < 0.5 && shPct < 1.0 {
                findings.append(
                    CoachFinding(
                        id: "exposure.low_contrast",
                        category: .exposureBalance,
                        severity: .tip,
                        title: "Плоский контраст (узкая гистограмма)",
                        explanation: "Большинство тонов сжато в узком диапазоне — типично для пасмурного неба, дымки или контровой засветки объектива.",
                        recommendation: "Проверьте точку чёрного и белого при проявке, а при съёмке ищите более выразительный направленный свет."
                    )
                )
            }
        }

        // 6. Apple Vision — Subject / Face Sharpness (ignoring bokeh background)
        if let primary = vision?.primarySubject, primary.sharpnessLevel == .soft {
            let subjectLabel = primary.kind == .face ? "на лице" : "на главном объекте"
            if hasShutterShakeWarning {
                findings.append(
                    CoachFinding(
                        id: "vision.subject_blur_shake",
                        category: .subjectSharpness,
                        severity: .critical,
                        title: "Подтверждённый смаз \(subjectLabel)",
                        explanation: "Детализация \(subjectLabel) заметно снижена (оценка резкости \(Int((primary.sharpnessScore * 100).rounded()))%), что напрямую совпадает с риском длинной выдержки.",
                        recommendation: "Укоротите выдержку до безопасного порога и проверьте кадр на 100% (клавиша F)."
                    )
                )
            } else if primary.kind == .face, let f = metadata.fNumber, f <= 2.0 {
                let fStr = metadata.formattedAperture ?? "—"
                findings.append(
                    CoachFinding(
                        id: "vision.face_soft_shallow_dof",
                        category: .subjectSharpness,
                        severity: .warning,
                        title: "Мягкий фокус на лице (\(fStr))",
                        explanation: "На сверхширокой диафрагме \(fStr) очень тонкая глубина резкости — фокус мог сместиться чуть вперёд или назад от глаз.",
                        recommendation: "Проверьте глаза на 100% (клавиша F). В похожем сюжете используйте Eye-AF или прикройте диафрагму до f/2.2–f/2.8."
                    )
                )
            } else {
                findings.append(
                    CoachFinding(
                        id: "vision.subject_soft",
                        category: .subjectSharpness,
                        severity: .warning,
                        title: "Пониженная резкость \(subjectLabel)",
                        explanation: "Анализ Apple Vision показывает невысокую микрорезкость \(subjectLabel) (оценка \(Int((primary.sharpnessScore * 100).rounded()))%). Возможно, промах автофокуса, движение или мягкая оптика.",
                        recommendation: "Увеличьте область объекта на 100% (клавиша F) или включите рамки (V) для визуальной проверки."
                    )
                )
            }
        }

        // 7. Apple Vision — Tilted Horizon
        if let vision, vision.hasSignificantHorizonTilt, let angle = vision.horizonAngleDegrees {
            let absAngle = abs(angle)
            let angleStr = String(format: "%.1f°", absAngle)
            let direction = angle > 0 ? "вправо" : "влево"
            let severity: FindingSeverity = absAngle >= 2.5 ? .warning : .tip
            findings.append(
                CoachFinding(
                    id: "vision.horizon_tilt",
                    category: .horizonTilt,
                    severity: severity,
                    title: "Горизонт завален на \(angleStr) \(direction)",
                    explanation: "Apple Vision определил наклон линии горизонта на \(angleStr) (уверенность \(Int((vision.horizonConfidence * 100).rounded()))%).",
                    recommendation: "Включите сетку третей (G) или линию горизонта (V) для оценки. При съёмке ориентируйтесь по электронному уровню камеры, а в редакторе выровняйте кадр на \(angleStr)."
                )
            )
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
            summaryHeadline = "Грубых ошибок по экспозиции не найдено"
        } else if overallSeverity == .critical {
            summaryHeadline = "Найдены серьёзные ошибки (\(actionableCount))"
        } else {
            summaryHeadline = "Есть рекомендации (\(actionableCount))"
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
