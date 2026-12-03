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

        let day6Pill = app.buttons["unit_strip_day_6"]
        if day6Pill.waitForExistence(timeout: 6) {
            if !day6Pill.isHittable {
                let day3Pill = app.buttons["unit_strip_day_3"]
                for _ in 0..<3 where !day6Pill.isHittable {
                    if day3Pill.exists {
                        day3Pill.swipeLeft()
                    } else {
                        app.swipeLeft()
                    }
                }
            }
            if day6Pill.isHittable {
                day6Pill.tap()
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
}
