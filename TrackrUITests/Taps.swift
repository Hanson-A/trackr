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
        shot("food-home")
        app.buttons["Quick add"].tap()
        sleep(1)
        let calories = app.textFields["Calories"]
        calories.tap()
        calories.typeText("250")
        XCTAssertEqual(calories.value as? String, "250", "the zero should not stay in front")
        shot("food-quick")
    }

    func test6Themes() {
        open("-tab", "workouts", "-theme", "dark"); shot("workouts-dark")
        open("-tab", "workouts", "-theme", "mono"); shot("workouts-mono")
        open("-sheet", "train"); shot("train-lemon")
        open("-tab", "nutrition", "-theme", "dark"); shot("nutrition-dark")
    }

    func testAFoodSearch() {
        open("-tab", "nutrition")
        app.swipeUp()
        sleep(1)
        shot("diary")
        app.buttons["Add to Lunch"].tap()
        sleep(1)
        let search = app.textFields["Search foods"]
        search.tap()
        search.typeText("banana")
        sleep(2)
        shot("food-search")
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Banana'")).firstMatch.tap()
        sleep(1)
        shot("portion")
        XCTAssertTrue(app.staticTexts["105"].exists, "a medium banana is 105 calories")
        app.buttons["save-food"].tap()
        sleep(1)
        XCTAssertTrue(app.buttons["Done, 1 added"].waitForExistence(timeout: 3))
        app.buttons["Clear search"].tap()
        search.tap()
        search.typeText("oreo\n")
        sleep(8)
        shot("food-brands")
        app.buttons["Close"].firstMatch.tap()
        sleep(1)
        XCTAssertTrue(app.staticTexts["Banana"].exists)
        app.buttons["Progress"].tap()
        sleep(2)
        shot("progress")
        app.swipeUp()
        sleep(1)
        shot("progress-weight")
    }

    func testBDescribe() {
        open("-tab", "nutrition")
        app.buttons["Add"].firstMatch.tap()
        app.buttons["Describe"].tap()
        sleep(1)
        app.typeText("2 eggs, 2 slices of white bread with a tbsp of butter and a coffee")
        app.buttons["Find the foods"].tap()
        sleep(4)
        shot("describe")
        for food in ["Egg", "White bread", "Butter", "Coffee, black"] { XCTAssertTrue(app.staticTexts[food].exists, "should find \(food)") }
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Add all'")).firstMatch.tap()
        sleep(1)
        XCTAssertTrue(app.buttons["Done, 4 added"].exists)
    }

    func testCBarcode() {
        open("-tab", "nutrition")
        app.buttons["Add"].firstMatch.tap()
        app.buttons["Scan"].tap()
        let ask = XCUIApplication(bundleIdentifier: "com.apple.springboard").alerts.firstMatch
        if ask.waitForExistence(timeout: 6) { shot("barcode-asks"); ask.buttons["Allow"].firstMatch.tap() }
        sleep(1)
        shot("barcode")
        app.textFields["Or type the number"].tap()
        app.typeText("3017620422003")
        app.buttons["Look it up"].tap()
        sleep(8)
        shot("barcode-found")
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS[c] 'nutella'")).firstMatch.exists)
    }

    func testDFocus() {
        open("-tab", "focus", "-fast")
        shot("focus-setup")
        app.buttons["Start"].tap()
        sleep(3)
        shot("focus-running")
        XCUIDevice.shared.perform(NSSelectorFromString("pressLockButton"))
        sleep(1)
        XCUIDevice.shared.press(.home)
        sleep(2)
        shot("focus-lock")
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let allow = springboard.buttons["Allow"].firstMatch
        if allow.waitForExistence(timeout: 2) { allow.tap() }
        sleep(1)
        // 25 seconds of focus, 5 of break, then the next block, all without opening the app.
        for i in 1...9 { sleep(4); shot("lock-\(i)") }
        let pause = springboard.buttons["Pause"].firstMatch
        if pause.waitForExistence(timeout: 3) { pause.tap(); sleep(3); shot("lock-paused") }
        app.activate()
        sleep(2)
        shot("focus-back")
    }

    /// Puts a real widget on the Home Screen.
    func testGHomeScreen() {
        open("-theme", "ember")
        sleep(3)
        XCUIDevice.shared.press(.home)
        sleep(2)
        let home = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        home.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.62)).press(forDuration: 2.5)
        sleep(1)
        shot("home-1")
        let edit = home.buttons["Edit"].firstMatch
        guard edit.waitForExistence(timeout: 3) else { return }
        edit.tap()
        sleep(1)
        home.buttons["Add Widget"].firstMatch.tap()
        sleep(3)
        shot("home-2")
        let search = home.searchFields.firstMatch
        guard search.waitForExistence(timeout: 5) else { return }
        search.tap()
        search.typeText("Trackr")
        sleep(3)
        shot("home-3")
        let hit = home.cells.matching(NSPredicate(format: "label CONTAINS 'Trackr'")).firstMatch
        if hit.exists { hit.tap() } else { home.staticTexts["Trackr"].firstMatch.tap() }
        sleep(3)
        shot("home-4")
        let add = home.buttons.matching(NSPredicate(format: "label CONTAINS 'Add Widget'")).firstMatch
        if add.exists { add.tap() }
        sleep(3)
        XCUIDevice.shared.press(.home)
        sleep(3)
        shot("home-5")
    }

    func testEWidgetsAndThemes() {
        for theme in ["lemon", "dark", "ember", "cobalt", "mono"] { open("-sheet", "widgets", "-theme", theme); shot("widgets-" + theme) }
        app.swipeUp()
        for theme in ["ember", "cobalt", "sunset", "mint", "signal"] {
            open("-tab", "today", "-theme", theme); shot("today-" + theme)
            open("-tab", "nutrition", "-theme", theme); shot("nutrition-" + theme)
        }
        open("-tab", "focus", "-theme", "ember"); shot("focus-ember")
        open("-tab", "you", "-theme", "ember")
        app.swipeUp()
        sleep(1)
        shot("you-themes")
        app.swipeUp(); app.swipeUp()
        sleep(1)
        shot("you-extras")
    }

    func testFGoals() {
        open("-tab", "nutrition")
        app.swipeUp(); app.swipeUp()
        app.buttons["Goals"].tap()
        sleep(1)
        shot("goals")
        app.swipeUp()
        sleep(1)
        shot("goals-bottom")
        app.buttons["Close"].firstMatch.tap()
        app.buttons["Add"].firstMatch.tap()
        app.buttons["Task"].tap()
        sleep(1)
        shot("task-form")
    }

    func testHOldDataSurvives() {
        open("-old", "yes")
        XCTAssertTrue(app.staticTexts["Old routine"].exists)
        app.tabBars.buttons["Nutrition"].tap()
        sleep(1)
        XCTAssertTrue(app.buttons["Cup 3, full"].exists)
        app.swipeUp()
        XCTAssertTrue(app.staticTexts["Old lunch"].exists)
        shot("old-nutrition")
        app.tabBars.buttons["Workouts"].tap()
        sleep(1)
        XCTAssertTrue(app.buttons["Old push day"].firstMatch.exists)
    }
}
