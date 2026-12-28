import XCTest

/// Uses the app the way a person would, with sample data, and takes pictures on the way.
final class Taps: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() { continueAfterFailure = true }

    private func open(_ extra: String...) {
        app = XCUIApplication()
        app.launchArguments = ["-demo"] + extra
        app.launch()
        sleep(3)
    }

    private func shot(_ name: String) {
        let picture = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        picture.name = "shot-" + name
        picture.lifetime = .keepAlways
        add(picture)
    }

    func test1TabBar() {
        open()
        shot("today")
        let bar = app.tabBars.firstMatch
        XCTAssertTrue(bar.waitForExistence(timeout: 5))
        let first = bar.buttons["Today"], last = bar.buttons["You"]
        first.press(forDuration: 0.5, thenDragTo: last, withVelocity: 120, thenHoldForDuration: 0.6)
        sleep(1)
        XCTAssertTrue(app.staticTexts["Show in app"].exists, "dragging the glass should change tab")
        shot("you")
        app.swipeUp(); app.swipeUp()
        sleep(1)
        shot("you-bottom")
        bar.buttons["Nutrition"].tap()
        sleep(2)
        shot("nutrition")
    }

    func test2Nutrition() {
        open("-tab", "nutrition")
        app.buttons["Not taken yet"].firstMatch.tap()
        sleep(1)
        app.buttons["Cup 6, empty"].tap()
        sleep(1)
        app.buttons["Cup 8, empty"].tap()
        sleep(2)
        XCTAssertTrue(app.buttons["Cup 8, full"].exists)
        XCTAssertFalse(app.buttons["Not taken yet"].exists)
        shot("nutrition-ticked")
    }

    func test3Workout() {
        open("-sheet", "train", "-theme", "dark")
        shot("train-dark")
        let weight = app.textFields["Weight, set 1"].firstMatch
        XCTAssertEqual(weight.value as? String, "130")
        weight.tap()
        sleep(1)
        shot("train-cleared")
        XCTAssertNotEqual(weight.value as? String, "130", "tapping should clear it")
        weight.typeText("5")
        XCTAssertEqual(weight.value as? String, "5", "the old number should be gone")
        app.textFields["Reps, set 1"].firstMatch.tap()
        sleep(1)
        XCTAssertEqual(weight.value as? String, "5")
        weight.tap()
        app.textFields["Reps, set 1"].firstMatch.tap()
        sleep(1)
        XCTAssertEqual(weight.value as? String, "5", "leaving it empty should keep the old number")
        app.swipeDown()
        app.buttons["Finish set 2"].firstMatch.tap()
        sleep(1)
        shot("train-ticked")
    }

    func test4Library() {
        open("-tab", "workouts")
        shot("workouts")
        app.buttons["New routine"].tap()
        sleep(1)
        app.buttons["Add exercise"].tap()
        sleep(2)
        shot("library")
        let search = app.textFields["Search exercises"]
        search.tap()
        search.typeText("chest supported")
        sleep(1)
        shot("library-supported")
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Chest Supported Row (Machine)'")).firstMatch.exists)
        app.buttons["Clear search"].tap()
        search.tap()
        search.typeText("chest press")
        sleep(1)
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Chest Press (Machine)'")).firstMatch.tap()
        sleep(1)
        shot("library-search")
        app.buttons["Add 1 exercise"].tap()
        sleep(1)
        shot("routine-form")
        XCTAssertTrue(app.staticTexts["Chest Press (Machine)"].exists)
        app.buttons["Close"].firstMatch.tap()
        sleep(1)
        app.buttons["Explore"].tap()
        sleep(1)
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Chest Press (Machine)'")).firstMatch.tap()
        sleep(2)
        shot("exercise")
    }

    func test7PlusFollowsTheScreen() {
        for (tab, title) in [("today", "New task"), ("nutrition", "Log food"), ("workouts", "New routine"), ("you", "New task")] {
            open("-tab", tab)
            app.buttons["Add"].firstMatch.tap()
            XCTAssertTrue(app.staticTexts[title].waitForExistence(timeout: 3), "+ on \(tab) should open \(title)")
            XCTAssertTrue(app.buttons["Medicine"].exists)
            if tab == "workouts" { shot("plus-workouts") }
        }
        open("-tab", "workouts", "-theme", "dark")
        app.buttons["Explore"].tap()
        sleep(2)
        shot("library-dark")
        let search = app.textFields["Search exercises"]
        search.tap()
        search.typeText("chest supported row")
        sleep(1)
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Chest Supported Row (Machine)'")).firstMatch.tap()
        sleep(2)
        shot("exercise-supported")
    }

    func test5FoodNumbers() {
        open("-tab", "nutrition")
        app.buttons["Add"].firstMatch.tap()
        sleep(1)
        XCTAssertTrue(app.staticTexts["Log food"].waitForExistence(timeout: 3), "+ on Nutrition should open food")
        XCTAssertTrue(app.buttons["Task"].exists)
        let calories = app.textFields["Calories"]
        calories.tap()
        calories.typeText("250")
        XCTAssertEqual(calories.value as? String, "250", "the zero should not stay in front")
        shot("food")
    }

    func test6Themes() {
        open("-tab", "workouts", "-theme", "dark"); shot("workouts-dark")
        open("-tab", "workouts", "-theme", "mono"); shot("workouts-mono")
        open("-sheet", "train"); shot("train-lemon")
        open("-tab", "nutrition", "-theme", "dark"); shot("nutrition-dark")
    }
}
