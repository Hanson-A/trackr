import XCTest

/// Uses the app the way a person would, with sample data, and takes pictures on the way.
final class Taps: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() { continueAfterFailure = true }

    private func open(_ extra: String...) {
        app = XCUIApplication()
        app.launchArguments = ["-demo"] + extra
        app.launch()
        sleep(4)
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

    /// Ticks a dose on the Medication page, then logs water past the goal.
    func test2Nutrition() {
        open("-tab", "nutrition")
        shot("bottles")
        XCTAssertEqual(app.buttons["Water"].firstMatch.value as? String, "1.25 / 2 L")
        app.buttons["Medication"].firstMatch.tap(); sleep(1)
        shot("medication")
        let dose = starting("Medicine name at 11")
        XCTAssertEqual(dose.value as? String, "Not taken yet")
        dose.tap(); sleep(1)
        XCTAssertEqual(dose.value as? String, "Taken")
        app.buttons["Close"].firstMatch.tap(); sleep(1)
        XCTAssertEqual(app.buttons["Medication"].firstMatch.value as? String, "All taken")
        app.buttons["Water"].firstMatch.tap(); sleep(1)
        shot("water")
        let amount = app.textFields["Amount"].firstMatch
        amount.tap(); amount.typeText("330")
        app.buttons["Log water"].firstMatch.tap(); sleep(2)
        shot("water-exact")
        XCTAssertTrue(app.staticTexts["1.58 L of 2 L"].exists)
        XCTAssertFalse(app.buttons["Log water"].firstMatch.isEnabled, "it waits for an amount")
        app.buttons["500 ml"].tap(); app.buttons["Log water"].firstMatch.tap(); sleep(2)
        shot("water-over")
        app.buttons["Close"].firstMatch.tap(); sleep(2)
        shot("nutrition-ticked")
        XCTAssertEqual(app.buttons["Water"].firstMatch.value as? String, "2.08 / 2 L", "it keeps counting past the goal")
        app.buttons["Water"].firstMatch.tap(); sleep(1)
        app.buttons["Empty it"].firstMatch.tap(); sleep(1)
        app.buttons.matching(identifier: "Empty it").allElementsBoundByIndex.last { $0.isHittable }?.tap(); sleep(1)
        app.buttons["Close"].firstMatch.tap(); sleep(2)
        XCTAssertEqual(app.buttons["Water"].firstMatch.value as? String, "0 / 2 L")
    }

    func test3Workout() {
        open("-sheet", "train", "-theme", "lemon-dark")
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
        open("-tab", "workouts", "-theme", "lemon-dark")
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
        open("-tab", "workouts", "-theme", "lemon-dark"); shot("workouts-dark")
        open("-tab", "workouts", "-theme", "mono"); shot("workouts-mono")
        open("-sheet", "train"); shot("train-lemon")
        open("-tab", "nutrition", "-theme", "lemon-dark"); shot("nutrition-dark")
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

    private func starting(_ text: String) -> XCUIElement { app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", text)).firstMatch }

    /// Plans food for tomorrow and today, then ticks, unticks, replaces and removes it.
    func testRPlanFood() {
        open("-tab", "nutrition")
        app.buttons["Add"].firstMatch.tap()
        sleep(1)
        app.buttons["Plan"].tap()
        sleep(1)
        XCTAssertTrue(app.buttons["Tomorrow"].isSelected, "the plan starts on tomorrow")
        app.buttons["Lunch"].firstMatch.tap()
        let search = app.textFields["Search foods"].firstMatch
        search.tap(); search.typeText("white bread")
        sleep(2)
        app.buttons["Add White bread"].firstMatch.tap()
        sleep(1)
        app.buttons["Clear search"].tap()
        starting("1 planned").tap()
        sleep(1)
        shot("plan-tomorrow")
        XCTAssertTrue(app.buttons["Remove White bread from the plan"].exists)
        // Two for today.
        app.buttons["plan-today"].tap()
        sleep(1)
        for food in ["white bread", "egg white"] {
            search.tap(); search.typeText(food)
            sleep(2)
            app.buttons["Add " + food.prefix(1).uppercased() + food.dropFirst()].firstMatch.tap()
            sleep(1)
            app.buttons["Clear search"].tap()
        }
        app.buttons["Done, 2 planned"].tap()
        sleep(2)
        shot("plan-ring")
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS '1,270'")).firstMatch.exists, "planned food isn't counted yet")
        app.swipeUp()
        sleep(1)
        shot("plan-diary")
        app.buttons["Not eaten yet, White bread"].tap()
        sleep(1)
        XCTAssertTrue(app.buttons["Ate White bread"].exists)
        shot("plan-ticked")
        app.buttons["Ate White bread"].tap()
        sleep(1)
        XCTAssertTrue(app.buttons["Not eaten yet, White bread"].exists, "the tick can be taken back")
        app.buttons["Not eaten yet, White bread"].tap()
        sleep(1)
        app.buttons["Options for Egg white"].tap()
        sleep(1)
        shot("plan-options")
        app.buttons["Replace"].tap()
        sleep(1)
        let other = app.textFields["Search foods"].firstMatch
        other.tap(); other.typeText("banana")
        sleep(2)
        shot("plan-replace")
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Add Banana'")).firstMatch.tap()
        sleep(2)
        XCTAssertFalse(app.buttons["Options for Egg white"].exists, "the replaced food is gone")
        XCTAssertTrue(starting("Banana").exists, "what was eaten instead is logged")
        shot("plan-replaced")
        // Tomorrow keeps its own plan.
        app.swipeDown(); app.swipeDown()
        sleep(1)
        app.buttons["Day after"].tap()
        sleep(2)
        shot("plan-ahead")
        app.swipeUp()
        sleep(1)
        XCTAssertFalse(app.buttons["Not eaten yet, White bread"].exists, "nothing to tick before the day comes")
        app.buttons["Options for White bread"].tap()
        sleep(1)
        app.buttons["Remove"].tap()
        sleep(1)
        XCTAssertFalse(app.buttons["Options for White bread"].exists)
    }

    /// The same in the dark.
    func testRPlanLooksDark() {
        open("-tab", "nutrition", "-theme", "gray-dark")
        app.buttons["Add"].firstMatch.tap()
        sleep(1)
        app.buttons["Plan"].tap()
        sleep(1)
        app.buttons["plan-today"].tap()
        app.buttons["Dinner"].firstMatch.tap()
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Add '")).allElementsBoundByIndex.first { $0.isHittable }?.tap()
        sleep(1)
        shot("plan-dark")
        app.buttons["Done, 1 planned"].tap()
        sleep(1)
        app.swipeUp()
        sleep(1)
        shot("plan-dark-diary")
    }

    /// Several foods in one meal, one of them 3 1/3 cups.
    func testIMeal() {
        open("-tab", "nutrition")
        app.buttons["Add"].firstMatch.tap()
        sleep(1)
        shot("food-home")
        app.buttons["Build meal"].tap()
        sleep(1)
        app.buttons["Add food"].firstMatch.tap()
        sleep(1)
        let search = app.textFields.matching(identifier: "Search foods").allElementsBoundByIndex.last!
        search.tap(); search.typeText("egg white")
        sleep(2)
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Egg white")).allElementsBoundByIndex.last { $0.isHittable }?.tap()
        sleep(1)
        starting("Portion").tap()
        sleep(1)
        app.buttons["1 cup"].firstMatch.tap()
        sleep(1)
        app.textFields["Amount"].firstMatch.tap()
        app.typeText("3")
        app.buttons["And ⅓"].tap()
        sleep(1)
        shot("meal-cups")
        XCTAssertTrue(app.staticTexts["421"].exists, "3 1/3 cups of egg white is 421 calories")
        app.buttons["save-food"].tap()
        sleep(1)
        app.buttons["Clear search"].tap()
        search.tap(); search.typeText("white bread")
        sleep(2)
        app.buttons["Add White bread"].firstMatch.tap()
        sleep(1)
        app.buttons["Done, 2 added"].tap()
        sleep(1)
        shot("meal-builder")
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS '3⅓ cups'")).firstMatch.exists)
        starting("Add meal, ").tap()
        sleep(1)
        app.buttons["Done, 1 added"].tap()
        sleep(1)
        shot("meal-ring")
        app.swipeUp()
        sleep(1)
        shot("meal-diary")
        let line = starting("Egg white and white bread")
        XCTAssertTrue(line.exists, "the meal should be one line")
        line.tap()
        sleep(1)
        shot("meal-menu")
        app.buttons["Split into separate foods"].tap()
        sleep(1)
        XCTAssertTrue(starting("White bread").exists)
    }

    func testJFastFood() {
        open("-tab", "nutrition")
        app.buttons["Add"].firstMatch.tap()
        sleep(1)
        app.buttons["Fast food"].tap()
        sleep(1)
        shot("fast-chains")
        starting("McDonald's").tap()
        sleep(1)
        shot("fast-mcdonalds")
        let search = app.textFields["Search the menu"]
        search.tap(); search.typeText("spicy mcchicken")
        sleep(1)
        starting("Spicy Habanero McChicken").tap()
        sleep(1)
        shot("fast-mcchicken")
        XCTAssertTrue(app.staticTexts["470"].exists)
        app.buttons["save-food"].tap()
        sleep(1)
        app.buttons["Done, 1 added"].firstMatch.tap()
        sleep(1)
        starting("Tim Hortons").tap()
        sleep(1)
        app.buttons["Drinks"].tap()
        sleep(1)
        shot("fast-tims")
        app.buttons["Add Double Double, choose a size"].tap()
        sleep(1)
        shot("fast-size")
        app.buttons["Large, 250 Cals"].tap()
        sleep(1)
        app.buttons["Done, 1 added"].firstMatch.tap()
        sleep(1)
        let all = app.textFields["Search foods"]
        all.tap(); all.typeText("big mac")
        sleep(2)
        shot("fast-search")
        XCTAssertTrue(starting("Big Mac").exists)
        app.buttons["Clear search"].tap()
        all.tap(); all.typeText("kirkland egg whites\n")
        sleep(12)
        shot("egg-whites")
        XCTAssertTrue(starting("Kirkland egg whites").exists)
        app.buttons["Done, 2 added"].tap()
        sleep(1)
        app.swipeUp()
        sleep(1)
        shot("fast-diary")
    }

    func testKHealth() {
        open("-tab", "you", "-page", "health")
        for _ in 0..<6 where !app.switches["Share with Apple Health"].isHittable { app.swipeUp() }
        shot("health-off")
        app.switches["Share with Apple Health"].tap()
        sleep(4)
        shot("health-asks")
        for name in ["Turn On All", "Turn All Categories On"] {
            for found in [app.staticTexts[name].firstMatch, app.buttons[name].firstMatch, app.cells[name].firstMatch] where found.exists { found.tap(); break }
        }
        sleep(1)
        let allow = app.buttons["Allow"].firstMatch
        if allow.waitForExistence(timeout: 3) { allow.tap() }
        sleep(5)
        shot("health-on")
        XCTAssertTrue(app.staticTexts["Health has 1270 Cals and 1250 ml today"].waitForExistence(timeout: 8), "the food and water should be in Apple Health")
    }

    /// Holds a pill to change it, uses the list on the add page, then deletes it.
    func testTMedicine() {
        open("-tab", "nutrition")
        app.buttons["Medication"].firstMatch.tap(); sleep(1)
        let pill = app.buttons["Medicine name, 1 capsule"].firstMatch
        XCTAssertTrue(pill.waitForExistence(timeout: 4))
        pill.press(forDuration: 1.2); sleep(1)
        shot("med-hold")
        app.buttons["Edit dose and times"].tap(); sleep(1)
        shot("med-edit")
        let dose = app.textFields["Dose"].firstMatch
        dose.tap(); dose.typeText(" twice")
        app.buttons["Remove time 2"].tap()
        app.buttons["Save"].firstMatch.tap(); sleep(2)
        XCTAssertFalse(starting("Medicine name at 11").exists, "its second time is gone")
        XCTAssertTrue(starting("Medicine name at 8").value as? String == "Taken", "the dose already taken stays taken")
        app.buttons["Close"].firstMatch.tap(); sleep(1)
        app.buttons["Add"].firstMatch.tap(); sleep(1)
        app.buttons["Medicine"].firstMatch.tap(); sleep(1)
        shot("med-list")
        XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS '1 capsule twice, 8:05'")).firstMatch.exists, "the list shows the new dose")
        app.buttons["Options for Medicine name"].tap(); sleep(1)
        shot("med-options")
        app.buttons["Edit"].firstMatch.tap(); sleep(1)
        let name = app.textFields.matching(identifier: "Name").allElementsBoundByIndex.last { $0.isHittable }!
        name.tap(); name.typeText(" plus")
        app.buttons["Save"].firstMatch.tap(); sleep(2)
        XCTAssertTrue(app.buttons["Options for Medicine name plus"].exists)
        app.buttons["Options for Medicine name plus"].tap(); sleep(1)
        app.buttons["Delete"].firstMatch.tap(); sleep(1)
        shot("med-delete")
        app.buttons.matching(identifier: "Delete").allElementsBoundByIndex.last { $0.isHittable }?.tap(); sleep(2)
        XCTAssertFalse(app.buttons["Options for Medicine name plus"].exists)
        shot("med-empty")
        app.swipeDown(velocity: .fast); sleep(1)
        XCTAssertEqual(app.buttons["Medication"].firstMatch.value as? String, "Add yours", "nothing left")
    }

    func testSGuideMore() {
        open("-tab", "you", "-guide", "yes")
        let low = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.62)), high = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.40))
        low.press(forDuration: 0.1, thenDragTo: high, withVelocity: 200, thenHoldForDuration: 0.5); sleep(1)
        shot("g-themes")
        open("-sheet", "widgets", "-guide", "yes"); shot("g-widgets")
    }

    /// The pictures in the guide for friends.
    func testSGuide() {
        let g = ["-guide", "yes"]
        func go(_ extra: String...) { app = XCUIApplication(); app.launchArguments = ["-demo"] + g + extra; app.launch(); sleep(5) }
        go(); shot("g-today")
        app.buttons["Routines"].tap(); sleep(2); shot("g-routines")
        go("-tab", "nutrition"); shot("g-nutrition")
        app.swipeUp(); sleep(2); shot("g-diary")
        app.buttons["Add to Lunch"].tap(); sleep(2)
        let search = app.textFields["Search foods"].firstMatch
        search.tap(); search.typeText("chicken"); sleep(2); app.swipeUp(); sleep(1); app.swipeDown(); sleep(1); shot("g-search")
        app.buttons["Clear search"].tap(); app.buttons["Plan"].tap(); sleep(1)
        starting("3 planned").tap(); sleep(1); shot("g-plan")
        go("-sheet", "train"); shot("g-train")
        go("-tab", "workouts"); shot("g-workouts")
        app.buttons["Explore"].tap(); sleep(3); shot("g-library")
        go("-tab", "focus"); shot("g-focus-setup")
        app.buttons["Start"].tap(); sleep(4); shot("g-focus")
        go("-tab", "you"); app.swipeUp(); sleep(2); shot("g-themes")
        go("-theme", "gray-dark"); shot("g-dark")
        go("-tab", "nutrition", "-theme", "cobalt-dark"); shot("g-dark-food")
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
        phone("dark")
        defer { phone("light") }
        open("-tab", "focus", "-fast", "-theme", "cobalt-phone")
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
        phone("light")
        open("-theme", "lemon-phone", "-taps", "-guide", "yes")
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
        // Ticking on the widget should reach the app.
        let circle = home.buttons["Mark Study session done"].firstMatch
        XCTAssertTrue(circle.waitForExistence(timeout: 5), "the widget should have circles")
        circle.tap()
        sleep(4)
        shot("home-6")
        XCTAssertFalse(home.buttons["Mark Study session done"].exists, "it should leave the widget")
        app.activate()
        sleep(3)
        shot("home-7")
        XCTAssertTrue(app.buttons["Mark Study session not done"].exists, "the app should know")
        // The widget and the app both follow the phone.
        XCUIDevice.shared.press(.home)
        phone("dark")
        sleep(4)
        shot("home-dark")
        app.activate()
        sleep(3)
        shot("app-dark")
        XCTAssertTrue(looksDark(), "the app should follow the phone")
        phone("light")
    }

    func testLRoutines() {
        open("-theme", "plain")
        shot("plain-today")
        app.buttons["Routines"].tap()
        sleep(1)
        shot("routines")
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Evening'")).firstMatch.tap()
        sleep(1)
        shot("routine-edit")
        let box = app.textFields["Add a task"]
        box.tap()
        box.typeText("Pack a bag\n")
        app.buttons["Save"].firstMatch.tap()
        sleep(1)
        app.buttons["Close"].firstMatch.tap()
        sleep(1)
        XCTAssertTrue(app.staticTexts["Pack a bag"].waitForExistence(timeout: 3), "a routine's task should show on its day")

        app.buttons["Plan your day"].tap()
        sleep(1)
        XCTAssertTrue(app.staticTexts["Call the bank"].exists, "yesterday's should wait here, not on Today")
        let plan = app.textFields["Add a task for today"]
        plan.tap()
        plan.typeText("Buy stamps\n")
        sleep(1)
        shot("plan")
        app.buttons["Get groceries"].firstMatch.tap()
        sleep(1)
        XCTAssertTrue(app.buttons["Remove Get groceries"].exists, "a task from before should go on today")
        app.buttons["Do today"].firstMatch.tap()
        sleep(1)
        app.swipeUp()
        sleep(1)
        shot("plan-bottom")
        app.buttons["Close"].firstMatch.tap()
        sleep(1)
        app.swipeUp()
        XCTAssertTrue(app.staticTexts["Buy stamps"].exists)
        XCTAssertTrue(app.staticTexts["Call the bank"].exists)

        app.buttons["Add"].firstMatch.tap()
        sleep(1)
        shot("task-new")
        app.textFields["Name"].tap()
        app.textFields["Name"].typeText("Stretch")
        app.buttons["Repeats, Never"].tap()
        sleep(1)
        shot("task-repeats")
        app.buttons["Morning, Every day"].tap()
        sleep(1)
        shot("task-in-routine")
        app.buttons["Add task"].tap()
        sleep(1)
        XCTAssertTrue(app.staticTexts["Stretch"].exists)
    }

    /// Turns the simulator light or dark. The Mac running it watches this file, and answers when it's done.
    private func phone(_ look: String) {
        let done = "/tmp/trackr-look-done"
        try? FileManager.default.removeItem(atPath: done)
        XCTAssertNoThrow(try look.write(toFile: "/tmp/trackr-look", atomically: true, encoding: .utf8))
        for _ in 0..<20 where !FileManager.default.fileExists(atPath: done) { sleep(1) }
        XCTAssertTrue(FileManager.default.fileExists(atPath: done), "the simulator didn't change")
        sleep(1)
    }

    /// Whether what's on screen is mostly dark.
    private func looksDark() -> Bool {
        guard let image = XCUIScreen.main.screenshot().image.cgImage else { return false }
        var pixel = [UInt8](repeating: 0, count: 4)
        let context = CGContext(data: &pixel, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
                                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        context?.interpolationQuality = .medium
        context?.draw(image, in: CGRect(x: 0, y: 0, width: 1, height: 1))
        return Int(pixel[0]) + Int(pixel[1]) + Int(pixel[2]) < 330
    }

    /// Match phone follows the phone, and Light and Dark don't.
    func testOMatchPhone() {
        phone("light")
        defer { phone("light") }
        open("-tab", "you", "-page", "colours", "-theme", "plain-phone")
        sleep(1)
        shot("phone-light")
        XCTAssertTrue(app.buttons["Match phone"].isSelected)
        XCTAssertFalse(looksDark(), "light phone, light app")
        phone("dark")
        sleep(4)
        shot("phone-dark")
        XCTAssertTrue(looksDark(), "it should change while the app is open")
        app.buttons["Light"].firstMatch.tap()
        sleep(1)
        shot("phone-dark-app-light")
        XCTAssertFalse(looksDark(), "Light stays light")
        app.buttons["Match phone"].tap()
        sleep(1)
        shot("phone-dark-again")
        XCTAssertTrue(looksDark(), "back to the phone")
        app.buttons["Add"].firstMatch.tap()
        sleep(1)
        shot("phone-dark-sheet")
        XCTAssertTrue(looksDark(), "sheets too")
        open("-tab", "nutrition", "-theme", "ember-phone")
        shot("phone-dark-launch")
        XCTAssertTrue(looksDark(), "it should open dark")
        phone("light")
        sleep(4)
        shot("phone-light-again")
        XCTAssertFalse(looksDark(), "and go light again")
    }

    /// The opening animation, held still at a few moments, and the grey theme.
    func testPSplashAndGray() {
        for time in ["0.0", "0.3", "0.5", "0.7", "0.95", "1.04", "1.4", "1.78"] {
            open("-tab", "today", "-theme", "gray-dark", "-splash", time)
            shot("splash-" + time.replacingOccurrences(of: ".", with: "_"))
        }
        open("-tab", "today", "-theme", "gray-dark")
        XCTAssertTrue(app.buttons["Plan your day"].isHittable, "the animation should be gone")
        XCUIDevice.shared.press(.home)
        sleep(2)
        app.activate()
        XCTAssertTrue(looksDark(), "coming back shouldn't play it again")
        shot("splash-back")
        for side in ["light", "dark"] {
            for tab in ["today", "nutrition", "focus", "workouts", "you"] {
                open("-tab", tab, "-theme", "gray-" + side)
                if tab == "you" { app.swipeUp(); sleep(1) }
                shot("gray-\(side)-\(tab)")
            }
            open("-sheet", "widgets", "-theme", "gray-" + side); shot("gray-\(side)-widgets")
            open("-theme", "gray-" + side)
            app.buttons["Add"].firstMatch.tap()
            sleep(1)
            shot("gray-\(side)-task")
        }
    }

    /// Every theme, light and dark, and the switch between them.
    func testNLooks() {
        for id in ["lemon", "ember", "cobalt", "sunset", "mint", "signal", "mono", "plain"] {
            for side in ["light", "dark"] {
                open("-tab", "today", "-theme", id + "-" + side); shot("look-\(id)-\(side)")
                app.tabBars.buttons["Nutrition"].tap()
                sleep(2)
                shot("food-\(id)-\(side)")
            }
        }
        open("-tab", "you", "-page", "colours", "-theme", "plain-light")
        sleep(1)
        shot("switch-1")
        app.buttons["Dark"].firstMatch.tap()
        sleep(1)
        shot("switch-2")
        XCTAssertTrue(app.buttons["Dark"].firstMatch.isSelected)
        for tab in ["focus", "workouts", "you"] { open("-tab", tab, "-theme", "plain-dark"); shot("pd-" + tab) }
        open("-sheet", "train", "-theme", "plain-dark"); shot("pd-train")
        open("-theme", "plain-dark")
        app.buttons["Add"].firstMatch.tap()
        sleep(1)
        shot("pd-task")
    }

    func testMPlain() {
        for tab in ["nutrition", "focus", "workouts", "you"] { open("-tab", tab, "-theme", "plain"); shot("plain-" + tab) }
        app.swipeUp()
        sleep(1)
        shot("plain-you-2")
        open("-sheet", "train", "-theme", "plain")
        shot("plain-train")
        open("-tab", "nutrition", "-theme", "plain")
        app.buttons["Add"].firstMatch.tap()
        sleep(1)
        shot("plain-food")
    }

    func testEWidgetsAndThemes() {
        for theme in ["plain-dark", "lemon-dark", "cobalt"] { open("-sheet", "widgets", "-theme", theme); shot("widgets-" + theme) }
        app.swipeUp()
        for theme in ["ember", "cobalt"] {
            open("-tab", "today", "-theme", theme); shot("today-" + theme)
            open("-tab", "nutrition", "-theme", theme); shot("nutrition-" + theme)
        }
        open("-tab", "focus", "-theme", "ember-dark"); shot("focus-ember")
        open("-tab", "you", "-page", "colours", "-theme", "ember-dark")
        sleep(1)
        shot("you-themes")
        app.swipeUp(); app.swipeUp()
        sleep(1)
        shot("you-extras")
    }

    /// Nutrition only shows the goals. Editing opens the page on You.
    func testFGoals() {
        open("-tab", "nutrition")
        app.swipeUp(); app.swipeUp()
        app.buttons["Goals"].tap()
        sleep(1)
        shot("goals")
        XCTAssertEqual(app.textFields.matching(NSPredicate(format: "label == 'Calories'")).count, 0, "nothing to edit here")
        app.buttons["Edit goals"].tap()
        sleep(2)
        shot("goals-page")
        let kcal = app.textFields["Calories"].firstMatch
        XCTAssertTrue(kcal.waitForExistence(timeout: 4), "it lands on the goals page")
        kcal.tap(); kcal.typeText("1800")
        app.textFields["Protein"].firstMatch.tap(); sleep(1)
        shot("goals-own")
        app.buttons["Keep protein, fit carbs and fat"].tap(); sleep(1)
        XCTAssertEqual(app.textFields["Fat"].firstMatch.value as? String, "56")
        func look(for thing: XCUIElement) { for _ in 0..<6 where !thing.isHittable { app.swipeUp(velocity: .slow) } }
        let weight = app.textFields["Weight"].firstMatch
        app.swipeUp(velocity: .slow); sleep(1); shot("goals-weight")
        look(for: weight); weight.tap(); weight.typeText("180")
        app.swipeUp(velocity: .slow); sleep(1)
        shot("goals-activity")
        let lose = app.buttons["Lose weight"].firstMatch
        look(for: lose); lose.tap(); sleep(1)
        app.sliders.firstMatch.adjust(toNormalizedSliderPosition: 1); sleep(1)
        shot("goals-pace")
        XCTAssertTrue(app.staticTexts["Lose 2 lb a week"].exists, "2 lb is the most")
        let use = app.buttons["Use these goals"].firstMatch
        look(for: use)
        shot("goals-suggested")
        use.tap(); sleep(1)
        XCTAssertTrue(app.buttons["Using these goals"].exists)
        app.navigationBars.buttons.firstMatch.tap(); sleep(1)
        shot("you-list")
        XCTAssertTrue(app.switches["Medicine"].exists, "the switches stay on You")
    }

    /// Two weeks that take turns, and changing one day leaves the plan alone.
    func testURepeat() {
        open("-tab", "nutrition", "-guide", "yes")
        app.buttons["Add"].firstMatch.tap(); sleep(1)
        app.buttons["Plan"].tap(); sleep(1)
        app.buttons["Repeat this plan"].tap(); sleep(1)
        shot("repeat")
        XCTAssertTrue(app.buttons["Remove Eggs and toast"].exists, "it starts with what was planned")
        app.switches["Take turns with a second week"].firstMatch.tap(); sleep(1)
        XCTAssertFalse(app.buttons["Plan 4 weeks"].isEnabled, "week 2 needs food first")
        let add = app.buttons.matching(identifier: "Add to Breakfast").allElementsBoundByIndex.last { $0.isHittable }
        add?.tap(); sleep(1)
        let search = app.textFields.matching(identifier: "Search foods").allElementsBoundByIndex.last { $0.isHittable }
        search?.tap(); search?.typeText("white bread"); sleep(2)
        app.buttons.matching(identifier: "Add White bread").allElementsBoundByIndex.last { $0.isHittable }?.tap(); sleep(1)
        app.buttons["Done, 1 added"].tap(); sleep(1)
        shot("repeat-week2")
        let save = app.buttons["Plan 4 weeks"].firstMatch
        for _ in 0..<4 where !save.isHittable { app.swipeUp() }
        save.tap(); sleep(2)
        shot("repeat-saved")
        XCTAssertTrue(starting("Two weeks taking turns").exists)
        app.buttons["Close"].firstMatch.tap(); sleep(1)
        func ahead(_ days: Int) { for _ in 0..<days { app.buttons["Day after"].tap(); usleep(500_000) } }
        func has(_ food: String) -> Bool { app.buttons["Options for \(food)"].exists }
        ahead(1); XCTAssertTrue(has("Eggs and toast")); XCTAssertFalse(has("White bread"))
        app.swipeUp(); sleep(1)
        app.buttons["Options for Eggs and toast"].tap(); sleep(1); app.buttons["Remove"].tap(); sleep(1)
        XCTAssertFalse(has("Eggs and toast"))
        app.swipeDown(); app.swipeDown(); sleep(1)
        ahead(1); XCTAssertTrue(has("Eggs and toast"), "only that one day changed")
        ahead(6); XCTAssertTrue(has("White bread"), "week 2"); XCTAssertFalse(has("Eggs and toast"))
        shot("repeat-day8")
        ahead(7); XCTAssertTrue(has("Eggs and toast"), "back to week 1")
    }

    /// Brands turn up by themselves, with icons that fit, and an icon can be changed.
    func testVBrands() {
        open("-tab", "nutrition")
        app.buttons["Add"].firstMatch.tap(); sleep(1)
        let search = app.textFields["Search foods"].firstMatch
        search.tap(); search.typeText("pepsi zero"); sleep(9)
        shot("brands-pepsi")
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label CONTAINS[c] 'pepsi' AND label BEGINSWITH 'Add '")).firstMatch.exists)
        for food in ["oreo", "egg"] { app.buttons["Clear search"].tap(); search.tap(); search.typeText(food); sleep(9); shot("brands-" + food) }
        app.buttons["Clear search"].tap(); search.tap(); search.typeText("banana"); sleep(2)
        starting("Banana").tap(); sleep(1)
        app.buttons["Change the icon"].tap(); sleep(1)
        shot("icon-picker")
        app.buttons["Cookie icon"].tap(); sleep(1)
        shot("icon-changed")
        app.buttons["Change the icon"].tap(); sleep(1)
        XCTAssertTrue(app.buttons["Cookie icon"].isSelected)
    }

    func testWYouPages() {
        open("-tab", "you", "-guide", "yes"); shot("you")
        app.swipeUp(); sleep(1); shot("you-bottom")
        for page in ["Colours", "Reminders", "Apple Health", "Workouts and focus", "Your data", "About Trackr"] {
            for _ in 0..<3 where !starting(page).isHittable { app.swipeUp() }
            starting(page).tap(); sleep(1); shot("you-" + page.lowercased().replacingOccurrences(of: " ", with: "-"))
            app.navigationBars.buttons.firstMatch.tap(); sleep(1)
        }
    }

    func testHOldDataSurvives() {
        open("-old", "yes")
        XCTAssertTrue(app.staticTexts["Old routine"].exists)
        app.tabBars.buttons["Nutrition"].tap()
        sleep(1)
        XCTAssertEqual(app.buttons["Water"].firstMatch.value as? String, "0.75 / 2 L")
        app.swipeUp()
        XCTAssertTrue(app.staticTexts["Old lunch"].exists)
        shot("old-nutrition")
        app.tabBars.buttons["Workouts"].tap()
        sleep(1)
        XCTAssertTrue(app.buttons["Old push day"].firstMatch.exists)
    }

    // MARK: 0.13

    private func look(for thing: XCUIElement) { for _ in 0..<6 where !thing.isHittable { app.swipeUp(velocity: .slow) } }

    /// The Runs side, a run from start to finish, and its page.
    func testXRuns() {
        open("-tab", "workouts")
        shot("workouts-tabs")
        app.buttons["Runs"].firstMatch.tap(); sleep(2)
        shot("runs")
        app.buttons["Start run"].firstMatch.tap(); sleep(12)
        shot("run-going")
        app.buttons["Pause"].firstMatch.tap(); sleep(2)
        shot("run-paused")
        app.buttons["Close, keeps it going"].firstMatch.tap(); sleep(2)
        shot("run-card")
        app.buttons["Open"].firstMatch.tap(); sleep(2)
        shot("run-reopened")
        app.buttons["Resume"].firstMatch.tap(); sleep(4)
        shot("run-resumed")
        XCTAssertTrue(app.buttons["Pause"].firstMatch.exists, "it should be going again")
        XCUIDevice.shared.press(.home); sleep(5)
        shot("run-island")
        XCUIDevice.shared.perform(NSSelectorFromString("pressLockButton")); sleep(1)
        XCUIDevice.shared.press(.home); sleep(3)
        let allow = XCUIApplication(bundleIdentifier: "com.apple.springboard").buttons["Allow"].firstMatch
        if allow.waitForExistence(timeout: 2) { allow.tap(); sleep(1) }
        shot("run-lock")
        app.activate(); sleep(2)
        app.buttons["Finish"].firstMatch.tap(); sleep(1)
        app.buttons["Finish and save"].firstMatch.tap(); sleep(4)
        shot("run-done")
        XCTAssertTrue(app.buttons["Share"].exists)
        app.swipeUp(); sleep(1)
        shot("run-done-2")
    }

    /// A treadmill run, corrected to what the treadmill said.
    func testXTreadmill() {
        open("-tab", "workouts", "-runs", "YES", "-theme", "gray-dark")
        app.buttons["Treadmill"].firstMatch.tap(); sleep(1)
        shot("treadmill-start")
        app.buttons["Start run"].firstMatch.tap(); sleep(8)
        shot("treadmill-going")
        app.buttons["Finish"].firstMatch.tap(); sleep(1)
        app.buttons["Finish and save"].firstMatch.tap(); sleep(2)
        let field = app.textFields["Treadmill distance"].firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap(); field.typeText("1.5")
        app.buttons["Use this"].firstMatch.tap(); sleep(2)
        shot("treadmill-fixed")
        XCTAssertTrue(app.staticTexts["1.50 km"].exists)
    }

    /// Both pictures, with and without the ends of the route.
    func testYShare() {
        open("-tab", "workouts", "-runs", "YES")
        let run = app.buttons.matching(NSPredicate(format: "label CONTAINS 'walk'")).firstMatch
        look(for: run); run.tap(); sleep(4)
        shot("walk")
        app.swipeUp(); sleep(1); shot("walk-splits"); app.swipeDown(); sleep(1)
        app.buttons["Share"].firstMatch.tap(); sleep(8)
        shot("share-map")
        app.switches["Hide where it starts and ends"].firstMatch.tap(); sleep(6)
        shot("share-map-full")
        app.buttons["My photo"].firstMatch.tap(); sleep(1)
        app.buttons["Calories"].firstMatch.tap()
        app.buttons["Choose a photo"].firstMatch.tap(); sleep(6)
        shot("share-picker")
        let photo = app.images.matching(NSPredicate(format: "label BEGINSWITH 'Photo'")).element(boundBy: 1)
        if photo.waitForExistence(timeout: 8) { photo.tap() } else { app.coordinate(withNormalizedOffset: CGVector(dx: 0.2, dy: 0.6)).tap() }
        sleep(5)
        shot("share-photo")
        let send = app.buttons["Share picture"].firstMatch
        look(for: send); send.tap()
        let sheet = app.otherElements["ActivityListView"].firstMatch
        let up = sheet.waitForExistence(timeout: 20)
        sleep(3)
        shot("share-sheet")
        XCTAssertTrue(up, "Apple's share sheet should open")
    }

    /// Sets a task to Alarm, leaves the app, and waits for it to ring.
    func testZAlarm() {
        open("-alarm", "YES")
        let task = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Leave for class'")).firstMatch
        look(for: task); task.tap(); sleep(2)
        shot("alarm-task")
        let remind = app.switches["Remind me"].firstMatch
        XCTAssertTrue(remind.waitForExistence(timeout: 5))
        look(for: remind); if remind.value as? String != "1" { remind.tap() }
        sleep(1)
        let alarm = app.buttons["Alarm"].firstMatch
        look(for: alarm); alarm.tap(); sleep(2)
        let board = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        shot("alarm-ask")
        for _ in 0..<2 { if board.alerts.buttons["Allow"].waitForExistence(timeout: 4) { board.alerts.buttons["Allow"].tap(); sleep(1) } }
        shot("alarm-set")
        let save = app.buttons["Save"].firstMatch
        look(for: save); save.tap(); sleep(3)
        XCUIDevice.shared.press(.home)
        var rang = false
        for _ in 0..<75 where !rang {
            sleep(4)
            rang = board.buttons["Snooze"].exists || board.buttons["Stop"].exists
        }
        shot("alarm-ringing")
        XCTAssertTrue(rang, "the alarm should ring")
    }
}
