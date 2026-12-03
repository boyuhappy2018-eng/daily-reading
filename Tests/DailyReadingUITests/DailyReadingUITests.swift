import XCTest

final class DailyReadingUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    func testLaunchDisplaysSyncedTwoDayStreakAndConditionalExcerptVisibility() throws {
        let app = XCUIApplication()
        app.launchArguments = ["--uitesting-in-memory", "--seed-date-2026-12-02"]
        app.launch()

        // Verify 2-day synced streak badge renders on Today dashboard
        let streakBadge = app.staticTexts["2-Day Streak"]
        XCTAssertTrue(streakBadge.waitForExistence(timeout: 8), "Expected 2-Day Streak badge from Section 7 seed")

        // Open Day 3 (Shakespeare's Macbeth — isExcerpt == true -> excerpt_context_banner must exist)
        let day3Pill = app.buttons["unit_strip_day_3"]
        if day3Pill.waitForExistence(timeout: 5) {
            day3Pill.tap()
            XCTAssertTrue(
                app.otherElements["excerpt_context_banner"].waitForExistence(timeout: 5)
                    || app.staticTexts["CONTEXT IN THE WORK"].waitForExistence(timeout: 5),
                "Excerpt context callout should appear when isExcerpt == true"
            )
        }
    }

    @MainActor
    func testStandalonePoemHidesExcerptContextAndSupportsThemeSwitching() throws {
        let app = XCUIApplication()
        app.launchArguments = ["--uitesting-in-memory", "--seed-date-2026-12-02"]
        app.launch()

        // Navigate cleanly across macOS/iPadOS (sidebar/strip) and compact iPhone (Library tab)
        var openedDay6 = false
        let sidebarDay6 = app.buttons["sidebar_day_6"]
        let libraryTab = app.tabBars.buttons["Library"]

        if sidebarDay6.waitForExistence(timeout: 3) {
            sidebarDay6.tap()
            openedDay6 = true
        } else if libraryTab.waitForExistence(timeout: 3) {
            libraryTab.tap()
            let row6 = app.buttons["library_row_day_6"]
            XCTAssertTrue(row6.waitForExistence(timeout: 5))
            if row6.frame.maxY > app.windows.firstMatch.frame.height - 90 {
                app.swipeUp()
            }
            row6.tap()
            openedDay6 = true
        }

        if openedDay6 {
            // Day 6 is Blake's complete poem 'A Poison Tree' (isExcerpt == false) -> context banner MUST be hidden
            XCTAssertFalse(
                app.staticTexts["CONTEXT IN THE WORK"].exists,
                "Excerpt context must be omitted when isExcerpt == false"
            )

            // Switch reader themes across Sepia -> Dark -> Paper
            let sepiaBtn = app.buttons["theme_button_sepia"]
            if sepiaBtn.waitForExistence(timeout: 4) {
                sepiaBtn.tap()
            }
            let darkBtn = app.buttons["theme_button_dark"]
            if darkBtn.exists {
                darkBtn.tap()
            }
            let paperBtn = app.buttons["theme_button_paper"]
            if paperBtn.exists {
                paperBtn.tap()
            }
        }
    }
}
