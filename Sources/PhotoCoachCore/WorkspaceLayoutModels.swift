import Foundation

public enum PanelSide: String, CaseIterable, Codable, Sendable {
    case left
    case right

    public var opposite: PanelSide {
        self == .left ? .right : .left
    }

    public func localizedName(in language: ResolvedLanguage) -> String {
        switch self {
        case .left:
            return language == .russian ? "Слева" : "Left"
        case .right:
            return language == .russian ? "Справа" : "Right"
        }
    }

    public func shortLocalizedName(in language: ResolvedLanguage) -> String {
        switch self {
        case .left:
            return language == .russian ? "Лев" : "L"
        case .right:
            return language == .russian ? "Прав" : "R"
        }
    }
}

public enum InspectorWidgetID: String, CaseIterable, Codable, Identifiable, Sendable {
    case photoCoach
    case aiCoach
    case histogram
    case shootingParams
    case cameraOptics
    case exposureCapture
    case fileInfo

    public var id: String { rawValue }

    public var systemImage: String {
        switch self {
        case .photoCoach:
            return "graduationcap"
        case .aiCoach:
            return "sparkles"
        case .histogram:
            return "chart.bar.xaxis"
        case .shootingParams:
            return "camera.aperture"
        case .cameraOptics:
            return "camera.metering.center.weighted"
        case .exposureCapture:
            return "slider.horizontal.below.rectangle"
        case .fileInfo:
            return "doc.text"
        }
    }

    public func localizedTitle(in language: ResolvedLanguage) -> String {
        switch self {
        case .photoCoach:
            return language == .russian ? "Фото-тренер" : "Photo Coach"
        case .aiCoach:
            return language == .russian ? "AI-тренинг" : "AI Coach"
        case .histogram:
            return language == .russian ? "Гистограмма" : "Histogram"
        case .shootingParams:
            return language == .russian ? "Параметры съёмки" : "Shooting Parameters"
        case .cameraOptics:
            return language == .russian ? "Камера и оптика" : "Camera & Optics"
        case .exposureCapture:
            return language == .russian ? "Экспозиция и съёмка" : "Exposure & Capture"
        case .fileInfo:
            return language == .russian ? "Файл" : "File"
        }
    }

    public func localizedSectionHeader(in language: ResolvedLanguage) -> String {
        localizedTitle(in: language).uppercased(with: language == .russian ? Locale(identifier: "ru_RU") : Locale(identifier: "en_US"))
    }

    public static let dragPayloadPrefix = "photoviewer-widget:"

    public var dragPayload: String {
        "\(Self.dragPayloadPrefix)\(rawValue)"
    }

    public static func fromDragPayload(_ payload: String) -> InspectorWidgetID? {
        guard payload.hasPrefix(dragPayloadPrefix) else { return nil }
        return InspectorWidgetID(rawValue: String(payload.dropFirst(dragPayloadPrefix.count)))
    }
}

public struct InspectorWidgetPlacement: Codable, Equatable, Identifiable, Sendable {
    public let id: InspectorWidgetID
    public var side: PanelSide
    public var isVisible: Bool
    public var isCollapsed: Bool

    public init(
        id: InspectorWidgetID,
        side: PanelSide,
        isVisible: Bool = true,
        isCollapsed: Bool = false
    ) {
        self.id = id
        self.side = side
        self.isVisible = isVisible
        self.isCollapsed = isCollapsed
    }
}

public enum WorkspaceLayoutPreset: String, CaseIterable, Codable, Sendable {
    case balancedSplit
    case classicRight
    case cullingMinimal

    public func localizedName(in language: ResolvedLanguage) -> String {
        switch self {
        case .balancedSplit:
            return language == .russian ? "Сбалансированный" : "Balanced"
        case .classicRight:
            return language == .russian ? "Всё справа" : "Classic Right"
        case .cullingMinimal:
            return language == .russian ? "Минимум" : "Minimal"
        }
    }
}

public struct WorkspaceLayoutConfig: Codable, Equatable, Sendable {
    public var isLeftSidebarVisible: Bool
    public var isRightSidebarVisible: Bool
    public var widgets: [InspectorWidgetPlacement]

    public init(
        isLeftSidebarVisible: Bool,
        isRightSidebarVisible: Bool,
        widgets: [InspectorWidgetPlacement]
    ) {
        self.isLeftSidebarVisible = isLeftSidebarVisible
        self.isRightSidebarVisible = isRightSidebarVisible
        self.widgets = widgets
        self.normalized()
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.isLeftSidebarVisible = try container.decodeIfPresent(Bool.self, forKey: .isLeftSidebarVisible) ?? true
        self.isRightSidebarVisible = try container.decodeIfPresent(Bool.self, forKey: .isRightSidebarVisible) ?? true
        self.widgets = try container.decodeIfPresent([InspectorWidgetPlacement].self, forKey: .widgets) ?? Self.defaultWidgets
        self.normalized()
    }

    public static var defaultWidgets: [InspectorWidgetPlacement] {
        [
            InspectorWidgetPlacement(id: .photoCoach, side: .left, isVisible: true, isCollapsed: false),
            InspectorWidgetPlacement(id: .aiCoach, side: .left, isVisible: true, isCollapsed: false),
            InspectorWidgetPlacement(id: .histogram, side: .right, isVisible: true, isCollapsed: false),
            InspectorWidgetPlacement(id: .shootingParams, side: .right, isVisible: true, isCollapsed: false),
            InspectorWidgetPlacement(id: .cameraOptics, side: .right, isVisible: true, isCollapsed: false),
            InspectorWidgetPlacement(id: .exposureCapture, side: .right, isVisible: true, isCollapsed: true),
            InspectorWidgetPlacement(id: .fileInfo, side: .right, isVisible: true, isCollapsed: true)
        ]
    }

    public static var defaultLayout: WorkspaceLayoutConfig {
        preset(.balancedSplit)
    }

    public static func preset(_ preset: WorkspaceLayoutPreset) -> WorkspaceLayoutConfig {
        switch preset {
        case .balancedSplit:
            return WorkspaceLayoutConfig(
                isLeftSidebarVisible: true,
                isRightSidebarVisible: true,
                widgets: defaultWidgets
            )
        case .classicRight:
            return WorkspaceLayoutConfig(
                isLeftSidebarVisible: false,
                isRightSidebarVisible: true,
                widgets: [
                    InspectorWidgetPlacement(id: .histogram, side: .right, isVisible: true, isCollapsed: false),
                    InspectorWidgetPlacement(id: .shootingParams, side: .right, isVisible: true, isCollapsed: false),
                    InspectorWidgetPlacement(id: .photoCoach, side: .right, isVisible: true, isCollapsed: false),
                    InspectorWidgetPlacement(id: .aiCoach, side: .right, isVisible: true, isCollapsed: false),
                    InspectorWidgetPlacement(id: .cameraOptics, side: .right, isVisible: true, isCollapsed: false),
                    InspectorWidgetPlacement(id: .exposureCapture, side: .right, isVisible: true, isCollapsed: true),
                    InspectorWidgetPlacement(id: .fileInfo, side: .right, isVisible: true, isCollapsed: true)
                ]
            )
        case .cullingMinimal:
            return WorkspaceLayoutConfig(
                isLeftSidebarVisible: true,
                isRightSidebarVisible: true,
                widgets: [
                    InspectorWidgetPlacement(id: .photoCoach, side: .left, isVisible: true, isCollapsed: false),
                    InspectorWidgetPlacement(id: .aiCoach, side: .left, isVisible: false, isCollapsed: false),
                    InspectorWidgetPlacement(id: .histogram, side: .right, isVisible: true, isCollapsed: false),
                    InspectorWidgetPlacement(id: .shootingParams, side: .right, isVisible: true, isCollapsed: false),
                    InspectorWidgetPlacement(id: .cameraOptics, side: .right, isVisible: false, isCollapsed: false),
                    InspectorWidgetPlacement(id: .exposureCapture, side: .right, isVisible: false, isCollapsed: true),
                    InspectorWidgetPlacement(id: .fileInfo, side: .right, isVisible: false, isCollapsed: true)
                ]
            )
        }
    }

    public mutating func normalized() {
        var seen = Set<InspectorWidgetID>()
        var result: [InspectorWidgetPlacement] = []
        result.reserveCapacity(InspectorWidgetID.allCases.count)

        for placement in widgets where seen.insert(placement.id).inserted {
            result.append(placement)
        }

        let defaultsByID = Dictionary(uniqueKeysWithValues: Self.defaultWidgets.map { ($0.id, $0) })
        for id in InspectorWidgetID.allCases where !seen.contains(id) {
            if let fallback = defaultsByID[id] {
                result.append(fallback)
            }
        }

        widgets = result
    }

    public func placement(for id: InspectorWidgetID) -> InspectorWidgetPlacement {
        if let found = widgets.first(where: { $0.id == id }) {
            return found
        }
        return Self.defaultWidgets.first(where: { $0.id == id })
            ?? InspectorWidgetPlacement(id: id, side: .right)
    }

    public func widgets(for side: PanelSide) -> [InspectorWidgetPlacement] {
        widgets.filter { $0.side == side }
    }

    public func visibleWidgets(for side: PanelSide) -> [InspectorWidgetPlacement] {
        widgets.filter { $0.side == side && $0.isVisible }
    }

    public func hasVisibleWidgets(on side: PanelSide) -> Bool {
        widgets.contains { $0.side == side && $0.isVisible }
    }

    public func isSidebarVisible(_ side: PanelSide) -> Bool {
        side == .left ? isLeftSidebarVisible : isRightSidebarVisible
    }

    public func isSidebarEffectivelyVisible(_ side: PanelSide) -> Bool {
        isSidebarVisible(side) && hasVisibleWidgets(on: side)
    }

    public func canMoveUp(_ id: InspectorWidgetID, visibleOnly: Bool = false) -> Bool {
        guard let current = widgets.first(where: { $0.id == id }) else { return false }
        let peers = visibleOnly ? visibleWidgets(for: current.side) : widgets(for: current.side)
        guard let peerIndex = peers.firstIndex(where: { $0.id == id }) else { return false }
        return peerIndex > 0
    }

    public func canMoveDown(_ id: InspectorWidgetID, visibleOnly: Bool = false) -> Bool {
        guard let current = widgets.first(where: { $0.id == id }) else { return false }
        let peers = visibleOnly ? visibleWidgets(for: current.side) : widgets(for: current.side)
        guard let peerIndex = peers.firstIndex(where: { $0.id == id }) else { return false }
        return peerIndex < peers.count - 1
    }

    public mutating func setSidebarVisible(_ visible: Bool, for side: PanelSide) {
        switch side {
        case .left:
            isLeftSidebarVisible = visible
        case .right:
            isRightSidebarVisible = visible
        }
    }

    /// Toggles sidebar visibility. Returns `false` if the user tried to turn ON a sidebar
    /// that has no widgets assigned to it at all (so the UI can offer customization).
    @discardableResult
    public mutating func toggleSidebar(_ side: PanelSide) -> Bool {
        if isSidebarEffectivelyVisible(side) {
            setSidebarVisible(false, for: side)
            return true
        }

        let assigned = widgets(for: side)
        guard !assigned.isEmpty else {
            return false
        }

        if !hasVisibleWidgets(on: side) {
            for index in widgets.indices where widgets[index].side == side {
                widgets[index].isVisible = true
            }
        }
        setSidebarVisible(true, for: side)
        return true
    }

    public mutating func setVisibility(_ visible: Bool, for id: InspectorWidgetID) {
        guard let index = widgets.firstIndex(where: { $0.id == id }) else { return }
        widgets[index].isVisible = visible
        if visible {
            setSidebarVisible(true, for: widgets[index].side)
        }
    }

    public mutating func toggleVisibility(of id: InspectorWidgetID) {
        guard let index = widgets.firstIndex(where: { $0.id == id }) else { return }
        let next = !widgets[index].isVisible
        widgets[index].isVisible = next
        if next {
            setSidebarVisible(true, for: widgets[index].side)
        }
    }

    public mutating func toggleCollapsed(of id: InspectorWidgetID) {
        guard let index = widgets.firstIndex(where: { $0.id == id }) else { return }
        widgets[index].isCollapsed.toggle()
    }

    public mutating func revealWidget(_ id: InspectorWidgetID) {
        guard let index = widgets.firstIndex(where: { $0.id == id }) else { return }
        widgets[index].isVisible = true
        widgets[index].isCollapsed = false
        setSidebarVisible(true, for: widgets[index].side)
    }

    public mutating func flipSide(of id: InspectorWidgetID) {
        guard let index = widgets.firstIndex(where: { $0.id == id }) else { return }
        let targetSide = widgets[index].side.opposite
        moveWidget(id, toSide: targetSide, before: nil)
    }

    public mutating func moveUp(_ id: InspectorWidgetID, visibleOnly: Bool = false) {
        guard let currentIndex = widgets.firstIndex(where: { $0.id == id }) else { return }
        let side = widgets[currentIndex].side
        var candidate = currentIndex - 1
        while candidate >= 0 {
            if widgets[candidate].side == side && (!visibleOnly || widgets[candidate].isVisible) {
                widgets.swapAt(currentIndex, candidate)
                return
            }
            candidate -= 1
        }
    }

    public mutating func moveDown(_ id: InspectorWidgetID, visibleOnly: Bool = false) {
        guard let currentIndex = widgets.firstIndex(where: { $0.id == id }) else { return }
        let side = widgets[currentIndex].side
        var candidate = currentIndex + 1
        while candidate < widgets.count {
            if widgets[candidate].side == side && (!visibleOnly || widgets[candidate].isVisible) {
                widgets.swapAt(currentIndex, candidate)
                return
            }
            candidate += 1
        }
    }

    public mutating func moveWidget(_ id: InspectorWidgetID, toSide targetSide: PanelSide, before targetID: InspectorWidgetID?) {
        guard let sourceIndex = widgets.firstIndex(where: { $0.id == id }) else { return }

        if targetID == id {
            widgets[sourceIndex].side = targetSide
            widgets[sourceIndex].isVisible = true
            setSidebarVisible(true, for: targetSide)
            return
        }

        var moved = widgets.remove(at: sourceIndex)
        moved.side = targetSide
        moved.isVisible = true

        if let targetID, let destIndex = widgets.firstIndex(where: { $0.id == targetID }) {
            widgets.insert(moved, at: destIndex)
        } else if let lastSameSideIndex = widgets.lastIndex(where: { $0.side == targetSide }) {
            widgets.insert(moved, at: lastSameSideIndex + 1)
        } else {
            widgets.append(moved)
        }

        setSidebarVisible(true, for: targetSide)
    }

    /// Direction-aware drop onto another widget card.
    /// Dragging downward within the same panel inserts after `targetID`;
    /// dragging upward or across panels inserts before `targetID`.
    public mutating func dropWidget(_ draggedID: InspectorWidgetID, onto targetID: InspectorWidgetID, on targetSide: PanelSide) {
        guard draggedID != targetID,
              let sourceIndex = widgets.firstIndex(where: { $0.id == draggedID }),
              let targetIndex = widgets.firstIndex(where: { $0.id == targetID }) else {
            return
        }

        let insertAfter = widgets[sourceIndex].side == targetSide && sourceIndex < targetIndex
        var moved = widgets.remove(at: sourceIndex)
        moved.side = targetSide
        moved.isVisible = true

        guard let updatedTargetIndex = widgets.firstIndex(where: { $0.id == targetID }) else {
            widgets.append(moved)
            setSidebarVisible(true, for: targetSide)
            return
        }

        widgets.insert(moved, at: insertAfter ? updatedTargetIndex + 1 : updatedTargetIndex)
        setSidebarVisible(true, for: targetSide)
    }

    public mutating func applyPreset(_ preset: WorkspaceLayoutPreset) {
        self = Self.preset(preset)
    }
}
