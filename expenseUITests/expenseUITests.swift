//  expenseUITests.swift
//  expenseUITests
//  Created by Kian AliAkbari on 12/1/26.

import XCTest

final class expenseUITests: XCTestCase {

    override func setUpWithError() throws {

        continueAfterFailure = false

    }

    override func tearDownWithError() throws {
    }

    @MainActor
    func testTabsNavigateWithDemoData() throws {
        let app = XCUIApplication()
        app.launchArguments += ["-seedDemo", "-didOnboard", "YES"]
        app.launch()

        let tabBar = app.tabBars.firstMatch
        XCTAssertTrue(tabBar.waitForExistence(timeout: 10))
        for name in ["Overview", "Activity", "Plan", "Settings"] {
            XCTAssertTrue(tabBar.buttons[name].exists, "Missing \(name) tab")
        }

        tabBar.buttons["Activity"].tap()
        XCTAssertTrue(app.navigationBars["Activity"].waitForExistence(timeout: 5))
        tabBar.buttons["Settings"].tap()
        XCTAssertTrue(app.navigationBars["Settings"].waitForExistence(timeout: 5))
    }

    @MainActor
    func testLaunchPerformance() throws {
        measure(metrics: [XCTApplicationLaunchMetric()]) {
            XCUIApplication().launch()
        }
    }
}
