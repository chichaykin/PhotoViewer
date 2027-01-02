import Foundation
import PhotoCoachCore
import XCTest

final class WorkspaceLayoutTests: XCTestCase {
    func testDefaultLayoutSplitsAnalysisLeftAndTechnicalRight() {
        let layout = WorkspaceLayoutConfig.defaultLayout

        XCTAssertTrue(layout.isLeftSidebarVisible)
        XCTAssertTrue(layout.isRightSidebarVisible)
        XCTAssertTrue(layout.isSidebarEffectivelyVisible(.left))
        XCTAssertTrue(layout.isSidebarEffectivelyVisible(.right))

        XCTAssertEqual(layout.visibleWidgets(for: .left).map(\.id), [.photoCoach, .aiCoach])
        XCTAssertEqual(
            layout.visibleWidgets(for: .right).map(\.id),
            [.histogram, .shootingParams, .cameraOptics, .exposureCapture, .fileInfo]
        )

        XCTAssertFalse(layout.placement(for: .photoCoach).isCollapsed)
        XCTAssertFalse(layout.placement(for: .aiCoach).isCollapsed)
        XCTAssertFalse(layout.placement(for: .histogram).isCollapsed)
        XCTAssertFalse(layout.placement(for: .shootingParams).isCollapsed)
        XCTAssertFalse(layout.placement(for: .cameraOptics).isCollapsed)
        XCTAssertTrue(layout.placement(for: .exposureCapture).isCollapsed)
        XCTAssertTrue(layout.placement(for: .fileInfo).isCollapsed)
    }

    func testAutoCollapseWhenAllWidgetsHiddenOnSide() {
        var layout = WorkspaceLayoutConfig.defaultLayout
        layout.toggleVisibility(of: .photoCoach)
        XCTAssertTrue(layout.isSidebarEffectivelyVisible(.left))

        layout.toggleVisibility(of: .aiCoach)
        XCTAssertFalse(layout.hasVisibleWidgets(on: .left))
        XCTAssertFalse(layout.isSidebarEffectivelyVisible(.left))

        // Toggling left sidebar back ON should unhide its assigned widgets
        let toggled = layout.toggleSidebar(.left)
        XCTAssertTrue(toggled)
        XCTAssertTrue(layout.isSidebarEffectivelyVisible(.left))
        XCTAssertEqual(layout.visibleWidgets(for: .left).map(\.id), [.photoCoach, .aiCoach])
    }

    func testToggleEmptySidebarReturnsFalse() {
        var layout = WorkspaceLayoutConfig.preset(.classicRight)
        XCTAssertTrue(layout.widgets(for: .left).isEmpty)
        XCTAssertFalse(layout.toggleSidebar(.left))
        XCTAssertFalse(layout.isSidebarEffectivelyVisible(.left))
    }

    func testFlipSideAndRevealWidget() {
        var layout = WorkspaceLayoutConfig.defaultLayout
        layout.setVisibility(false, for: .photoCoach)
        layout.setSidebarVisible(false, for: .left)

        layout.revealWidget(.photoCoach)
        XCTAssertTrue(layout.placement(for: .photoCoach).isVisible)
        XCTAssertFalse(layout.placement(for: .photoCoach).isCollapsed)
        XCTAssertTrue(layout.isSidebarEffectivelyVisible(.left))

        layout.flipSide(of: .photoCoach)
        XCTAssertEqual(layout.placement(for: .photoCoach).side, .right)
        XCTAssertEqual(layout.visibleWidgets(for: .right).last?.id, .photoCoach)
        XCTAssertEqual(layout.visibleWidgets(for: .left).map(\.id), [.aiCoach])
    }

    func testMoveUpAndDownRespectsVisibleOnly() {
        var layout = WorkspaceLayoutConfig.defaultLayout
        // Right order: histogram, shootingParams, cameraOptics, exposureCapture, fileInfo
        layout.setVisibility(false, for: .cameraOptics)

        XCTAssertFalse(layout.canMoveUp(.histogram, visibleOnly: true))
        XCTAssertTrue(layout.canMoveDown(.histogram, visibleOnly: true))

        // Moving exposureCapture up with visibleOnly: true skips hidden cameraOptics
        layout.moveUp(.exposureCapture, visibleOnly: true)
        XCTAssertEqual(
            layout.visibleWidgets(for: .right).map(\.id),
            [.histogram, .exposureCapture, .shootingParams, .fileInfo]
        )

        layout.moveDown(.exposureCapture, visibleOnly: true)
        XCTAssertEqual(
            layout.visibleWidgets(for: .right).map(\.id),
            [.histogram, .shootingParams, .exposureCapture, .fileInfo]
        )
    }

    func testDragAndDropMoveWidget() {
        var layout = WorkspaceLayoutConfig.defaultLayout

        // Move aiCoach from left to right before shootingParams
        layout.moveWidget(.aiCoach, toSide: .right, before: .shootingParams)
        XCTAssertEqual(layout.visibleWidgets(for: .left).map(\.id), [.photoCoach])
        XCTAssertEqual(
            layout.visibleWidgets(for: .right).map(\.id),
            [.histogram, .aiCoach, .shootingParams, .cameraOptics, .exposureCapture, .fileInfo]
        )

        // Append photoCoach to bottom of right panel -> left panel auto-collapses
        layout.moveWidget(.photoCoach, toSide: .right, before: nil)
        XCTAssertFalse(layout.isSidebarEffectivelyVisible(.left))
        XCTAssertEqual(layout.visibleWidgets(for: .right).last?.id, .photoCoach)

        // Drag histogram back onto empty left panel
        layout.moveWidget(.histogram, toSide: .left, before: nil)
        XCTAssertTrue(layout.isSidebarEffectivelyVisible(.left))
        XCTAssertEqual(layout.visibleWidgets(for: .left).map(\.id), [.histogram])
    }

    func testDropWidgetOntoHandlesDownwardUpwardAndCrossSideDrops() {
        var layout = WorkspaceLayoutConfig.defaultLayout

        // Downward drop on 2-item left panel swaps order
        layout.dropWidget(.photoCoach, onto: .aiCoach, on: .left)
        XCTAssertEqual(layout.visibleWidgets(for: .left).map(\.id), [.aiCoach, .photoCoach])

        // Upward drop moves photoCoach back before aiCoach
        layout.dropWidget(.photoCoach, onto: .aiCoach, on: .left)
        XCTAssertEqual(layout.visibleWidgets(for: .left).map(\.id), [.photoCoach, .aiCoach])

        // Multi-item downward drop on right panel inserts AFTER target
        layout.dropWidget(.histogram, onto: .cameraOptics, on: .right)
        XCTAssertEqual(
            layout.visibleWidgets(for: .right).map(\.id),
            [.shootingParams, .cameraOptics, .histogram, .exposureCapture, .fileInfo]
        )

        // Cross-side drop onto middle card inserts BEFORE target
        layout.dropWidget(.aiCoach, onto: .cameraOptics, on: .right)
        XCTAssertEqual(layout.visibleWidgets(for: .left).map(\.id), [.photoCoach])
        XCTAssertEqual(
            layout.visibleWidgets(for: .right).map(\.id),
            [.shootingParams, .aiCoach, .cameraOptics, .histogram, .exposureCapture, .fileInfo]
        )
    }

    func testDragPayloadRoundTrip() {
        for id in InspectorWidgetID.allCases {
            let payload = id.dragPayload
            XCTAssertEqual(InspectorWidgetID.fromDragPayload(payload), id)
        }
        XCTAssertNil(InspectorWidgetID.fromDragPayload("file:///tmp/photo.jpg"))
        XCTAssertNil(InspectorWidgetID.fromDragPayload("photoviewer-widget:nonexistent"))
    }

    func testCodableAndNormalization() throws {
        let partial = WorkspaceLayoutConfig(
            isLeftSidebarVisible: true,
            isRightSidebarVisible: false,
            widgets: [
                InspectorWidgetPlacement(id: .fileInfo, side: .left, isVisible: true, isCollapsed: false),
                InspectorWidgetPlacement(id: .fileInfo, side: .right, isVisible: false, isCollapsed: true)
            ]
        )

        // Deduplicated and missing IDs appended
        XCTAssertEqual(partial.widgets.count, InspectorWidgetID.allCases.count)
        XCTAssertEqual(partial.widgets.first?.id, .fileInfo)
        XCTAssertEqual(partial.widgets.first?.side, .left)
        XCTAssertEqual(partial.widgets.filter { $0.id == .fileInfo }.count, 1)

        let data = try JSONEncoder().encode(partial)
        let decoded = try JSONDecoder().decode(WorkspaceLayoutConfig.self, from: data)
        XCTAssertEqual(decoded, partial)
    }

    func testPresetsAndLocalization() {
        let classic = WorkspaceLayoutConfig.preset(.classicRight)
        XCTAssertFalse(classic.isSidebarEffectivelyVisible(.left))
        XCTAssertEqual(classic.visibleWidgets(for: .right).count, InspectorWidgetID.allCases.count)

        let minimal = WorkspaceLayoutConfig.preset(.cullingMinimal)
        XCTAssertEqual(minimal.visibleWidgets(for: .left).map(\.id), [.photoCoach])
        XCTAssertEqual(minimal.visibleWidgets(for: .right).map(\.id), [.histogram, .shootingParams])

        XCTAssertEqual(PanelSide.left.localizedName(in: .russian), "Слева")
        XCTAssertEqual(PanelSide.left.localizedName(in: .english), "Left")
        XCTAssertEqual(InspectorWidgetID.photoCoach.localizedTitle(in: .russian), "Фото-тренер")
        XCTAssertEqual(InspectorWidgetID.aiCoach.localizedTitle(in: .english), "AI Coach")
        XCTAssertEqual(WorkspaceLayoutPreset.balancedSplit.localizedName(in: .russian), "Сбалансированный")
        XCTAssertEqual(WorkspaceLayoutPreset.cullingMinimal.localizedName(in: .english), "Minimal")
    }
}
