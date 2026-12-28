import XCTest

@MainActor
final class ActiveWorkoutUITests: XCTestCase {

    // MARK: - Methods

    override func setUpWithError() throws {
        continueAfterFailure = false
        try super.setUpWithError()
    }

    func testStartWorkout_logSetAndSave_dismissesToProgramEditor() {
        let app = XCUIApplication.launchedForTesting()
        addProgram(in: app, named: "Push Pull Legs")

        app.staticTexts["Push Pull Legs"].tap()
        app.buttons["Start Workout"].tap()

        XCTAssertTrue(
            app.navigationBars["Push"].waitForExistence(timeout: 5.0), "The workout screen shows the seeded day's name."
        )

        app.steppers["Reps: 10"].buttons["Increment"].tap()

        let completion = completionButton(in: app)
        XCTAssertEqual(completion.value as? String, "Not completed", "Changing reps leaves the set unchecked.")
        completion.tap()

        let toggle = app.switches["Increase Next Time for Bench Press"]
        toggle.switches.element.tap()

        XCTAssertEqual(toggle.value as? String, "1", "The exercise is flagged to increase next time.")

        app.textFields["Weight"].tap()
        let keyboard = app.keyboards.element
        XCTAssertTrue(keyboard.waitForExistence(timeout: 5.0), "The weight keyboard is visible before saving.")

        app.buttons["Save"].tap()
        XCTAssertTrue(
            app.navigationBars["Push Pull Legs"].waitForExistence(timeout: 5.0),
            "Saving the workout dismisses back to the program editor it was started from."
        )
        XCTAssertTrue(
            app.navigationBars["Push"].waitForNonExistence(timeout: 5.0), "The saved workout sheet disappears."
        )
        XCTAssertTrue(keyboard.waitForNonExistence(timeout: 5.0), "Saving dismisses the weight keyboard.")

        app.buttons["Start Workout"].tap()
        XCTAssertTrue(app.navigationBars["Push"].waitForExistence(timeout: 5.0), "The day cycles back around to Push.")

        let reminder = increaseTodayReminder(in: app)
        XCTAssertTrue(
            reminder.waitForExistence(timeout: 5.0), "The flagged exercise shows its reminder in the next session."
        )
        XCTAssertLessThan(
            reminder.frame.maxY, app.staticTexts["Working"].frame.minY, "The reminder appears above the first set."
        )
        XCTAssertEqual(toggle.value as? String, "0", "The next workout starts with a fresh reminder switch.")
        XCTAssertEqual(completion.value as? String, "Not completed", "The next workout starts unchecked.")

        app.textFields["Weight"].tap()
        XCTAssertTrue(keyboard.waitForExistence(timeout: 5.0), "The keyboard is visible before tapping the reminder.")

        reminder.tap()
        XCTAssertTrue(keyboard.waitForNonExistence(timeout: 5.0), "Tapping the reminder dismisses the keyboard.")
        XCTAssertEqual(toggle.value as? String, "0", "Tapping today's reminder leaves the switch for next time off.")
    }

    func testExerciseWithTwoSets_tracksCompletionSeparatelyAndSharesOneReminder() {
        let app = XCUIApplication.launchedForTesting()
        addProgram(in: app, named: "Push Pull Legs", setCount: 2)

        app.staticTexts["Push Pull Legs"].tap()
        app.buttons["Start Workout"].tap()

        let weights = app.textFields.matching(identifier: "Weight")
        XCTAssertTrue(weights.element(boundBy: 1).waitForExistence(timeout: 5.0), "Both sets are ready to log.")

        let reminders = app.switches.matching(NSPredicate(format: "label BEGINSWITH %@", "Increase Next Time"))

        XCTAssertEqual(reminders.count, 1, "Both sets share one exercise reminder.")
        XCTAssertEqual(reminders.element.label, "Increase Next Time for Bench Press", "The switch names its exercise.")

        let first = completionButton(in: app)
        let second = completionButton(in: app, setNumber: 2)
        second.tap()

        XCTAssertEqual(second.value as? String, "Completed", "The second set announces its completed state.")
        XCTAssertEqual(first.value as? String, "Not completed", "The first set stays unchecked.")

        first.tap()
        second.tap()

        XCTAssertEqual(first.value as? String, "Completed", "Unchecking the second set keeps the first checked.")
        XCTAssertEqual(second.value as? String, "Not completed", "The second set can be unchecked.")
        XCTAssertTrue(reminders.element.isEnabled, "One remaining completed set keeps the reminder enabled.")
        XCTAssertTrue(app.buttons["Save"].isEnabled, "One remaining completed set keeps Save enabled.")
    }

    func testTogglingCompletion_dismissesKeyboardAndPreservesReminderChoice() {
        let app = XCUIApplication.launchedForTesting()
        addProgram(in: app, named: "Push Pull Legs")

        app.staticTexts["Push Pull Legs"].tap()
        app.buttons["Start Workout"].tap()

        let completion = completionButton(in: app)
        XCTAssertTrue(completion.waitForExistence(timeout: 5.0), "The set has a named completion button.")

        let save = app.buttons["Save"]
        XCTAssertFalse(save.isEnabled, "Save requires a completed set.")

        let toggle = app.switches["Increase Next Time for Bench Press"]
        XCTAssertFalse(toggle.isEnabled, "The reminder requires a completed set for its exercise.")

        app.textFields["Weight"].tap()
        let keyboard = app.keyboards.element
        XCTAssertTrue(keyboard.waitForExistence(timeout: 5.0), "The keyboard appears before tapping the reminder.")

        toggle.coordinate(withNormalizedOffset: CGVector(dx: 0.2, dy: 0.5)).tap()
        XCTAssertTrue(keyboard.waitForNonExistence(timeout: 5.0), "The disabled reminder label dismisses the keyboard.")

        app.textFields["Weight"].tap()
        XCTAssertTrue(keyboard.waitForExistence(timeout: 5.0), "The weight keyboard is visible before completion.")
        completion.tap()

        XCTAssertTrue(keyboard.waitForNonExistence(timeout: 5.0), "Checking the set dismisses the keyboard.")
        XCTAssertTrue(save.isEnabled, "Checking a set enables Save.")
        XCTAssertTrue(toggle.isEnabled, "Checking a set enables its exercise reminder.")

        toggle.switches.element.tap()
        XCTAssertEqual(toggle.value as? String, "1", "The exercise is flagged for an increase.")
        completion.tap()

        XCTAssertFalse(save.isEnabled, "Unchecking the last set disables Save.")
        XCTAssertFalse(toggle.isEnabled, "Unchecking the last set disables the reminder.")

        completion.tap()
        XCTAssertTrue(toggle.isEnabled, "Rechecking the set enables the reminder again.")
        XCTAssertEqual(toggle.value as? String, "1", "Rechecking the set preserves the draft reminder.")
    }

    func testDayWithoutSets_explainsHowToAddSetsAndDisablesSave() {
        let app = XCUIApplication.launchedForTesting()
        addProgram(in: app, named: "Push Pull Legs", setCount: 0)

        app.staticTexts["Push Pull Legs"].tap()
        app.buttons["Start Workout"].tap()

        let message = app.staticTexts["This day has no sets. Cancel this workout and add sets in the program editor."]
        XCTAssertTrue(message.waitForExistence(timeout: 5.0), "The workout explains how to add sets.")

        XCTAssertFalse(app.buttons["Save"].isEnabled, "An empty workout cannot be saved.")
        XCTAssertTrue(app.buttons["Cancel"].isEnabled, "Cancel is available to return to the program editor.")
    }

    func testSwipingUnchangedWorkout_keepsSheetPresented() {
        let app = XCUIApplication.launchedForTesting()
        addProgram(in: app, named: "Push Pull Legs")

        app.staticTexts["Push Pull Legs"].tap()
        app.buttons["Start Workout"].tap()

        let workoutBar = app.navigationBars["Push"]
        XCTAssertTrue(workoutBar.waitForExistence(timeout: 5.0), "The unchanged workout is ready to log.")

        let start = workoutBar.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        start.press(forDuration: 0.1, thenDragTo: start.withOffset(CGVector(dx: .zero, dy: 450.0)))

        XCTAssertFalse(
            workoutBar.waitForNonExistence(timeout: 2.0),
            "Swiping down cannot discard a seeded workout, even before its values change."
        )
        XCTAssertTrue(app.buttons["Cancel"].isHittable, "The workout still offers its explicit Cancel action.")
    }

    func testCancelThenKeepWorkingOut_preservesEditsAndDismissesKeyboard() {
        let app = XCUIApplication.launchedForTesting()
        addProgram(in: app, named: "Push Pull Legs")

        app.staticTexts["Push Pull Legs"].tap()
        app.buttons["Start Workout"].tap()

        let completion = completionButton(in: app)
        completion.tap()

        app.steppers["Reps: 10"].buttons["Increment"].tap()

        let toggle = app.switches["Increase Next Time for Bench Press"]
        toggle.switches.element.tap()

        let weightField = app.textFields["Weight"]
        XCTAssertEqual(weightField.elementType, .textField, "Workout weight keeps its editable text field role.")
        weightField.tap()

        let originalWeight = weightField.value as? String ?? ""
        weightField.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: originalWeight.count) + "42")

        let keyboard = app.keyboards.element
        XCTAssertTrue(keyboard.waitForExistence(timeout: 5.0), "The weight keyboard is visible before Cancel.")

        app.buttons["Cancel"].tap()

        let confirmationTitle = app.staticTexts["Discard Workout?"]
        XCTAssertTrue(confirmationTitle.waitForExistence(timeout: 5.0), "Cancel asks before discarding the workout.")
        XCTAssertTrue(
            app.staticTexts["This workout hasn't been saved."].exists,
            "The confirmation explains why the workout needs a discard decision."
        )
        XCTAssertTrue(keyboard.waitForNonExistence(timeout: 5.0), "Cancel dismisses the weight keyboard.")

        let keepWorkingOutButton = app.buttons["Keep Working Out"]
        if keepWorkingOutButton.exists {
            keepWorkingOutButton.tap()
        } else {
            app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.9)).tap()
        }

        XCTAssertTrue(
            confirmationTitle.waitForNonExistence(timeout: 5.0), "Keeping the workout closes the confirmation."
        )
        XCTAssertTrue(app.navigationBars["Push"].exists, "Keeping the workout leaves its sheet presented.")
        XCTAssertEqual(completion.value as? String, "Completed", "Keeping the workout preserves completion.")
        XCTAssertTrue(app.steppers["Reps: 11"].exists, "Keeping the workout preserves the edited reps.")
        XCTAssertEqual(toggle.value as? String, "1", "Keeping the workout preserves its reminder flag.")
        XCTAssertEqual(
            weightField.value as? String,
            "42 kilograms",
            "Keeping the workout preserves its edited weight and unit."
        )
        XCTAssertFalse(keyboard.exists, "Keeping the workout leaves the weight field unfocused.")
    }

    func testCancelThenDiscard_restartsWithUnsavedDefaults() {
        let app = XCUIApplication.launchedForTesting()
        addProgram(in: app, named: "Push Pull Legs")

        app.staticTexts["Push Pull Legs"].tap()
        app.buttons["Start Workout"].tap()
        app.steppers["Reps: 10"].buttons["Increment"].tap()

        let completion = completionButton(in: app)
        completion.tap()

        let toggle = app.switches["Increase Next Time for Bench Press"]
        toggle.switches.element.tap()

        XCTAssertEqual(toggle.value as? String, "1", "The workout has an unsaved reminder before it is discarded.")

        app.buttons["Cancel"].tap()
        XCTAssertTrue(
            app.staticTexts["Discard Workout?"].waitForExistence(timeout: 5.0), "Cancel presents discard confirmation."
        )

        app.buttons["Discard Workout"].tap()

        XCTAssertTrue(
            app.navigationBars["Push"].waitForNonExistence(timeout: 5.0), "Discarding removes the workout sheet."
        )
        XCTAssertTrue(
            app.navigationBars["Push Pull Legs"].waitForExistence(timeout: 5.0),
            "Discarding returns to the program editor."
        )

        app.buttons["Start Workout"].tap()

        XCTAssertTrue(
            app.navigationBars["Push"].waitForExistence(timeout: 5.0), "A fresh workout starts from the program."
        )
        XCTAssertTrue(app.steppers["Reps: 10"].exists, "The fresh workout uses the program's original reps.")
        XCTAssertEqual(completion.value as? String, "Not completed", "Discarding clears completion.")
        XCTAssertEqual(
            toggle.value as? String, "0", "The discarded reminder does not carry into the fresh workout."
        )
        XCTAssertFalse(
            increaseTodayReminder(in: app).exists, "Discarding does not save a reminder into history."
        )
    }

    func testTappingBlankSpace_dismissesWeightKeyboard() {
        let app = XCUIApplication.launchedForTesting()
        addProgram(in: app, named: "Push Pull Legs")

        app.staticTexts["Push Pull Legs"].tap()
        app.buttons["Start Workout"].tap()
        app.textFields["Weight"].tap()

        let keyboard = app.keyboards.element
        XCTAssertTrue(keyboard.waitForExistence(timeout: 5.0), "Tapping the weight field shows the number keyboard.")

        app.blankSpace(below: app.switches["Increase Next Time for Bench Press"]).tap()

        XCTAssertTrue(
            keyboard.waitForNonExistence(timeout: 5.0), "Tapping outside the weight field dismisses the keyboard."
        )
    }

    func testDraggingFromContent_dismissesWeightKeyboard() {
        let app = XCUIApplication.launchedForTesting()
        addProgram(in: app, named: "Push Pull Legs")

        app.staticTexts["Push Pull Legs"].tap()
        app.buttons["Start Workout"].tap()
        app.textFields["Weight"].tap()

        let keyboard = app.keyboards.element
        XCTAssertTrue(keyboard.waitForExistence(timeout: 5.0), "Tapping the weight field shows the number keyboard.")

        let start = app.staticTexts["Bench Press"].coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        start.press(forDuration: 0.1, thenDragTo: start.withOffset(CGVector(dx: .zero, dy: -50.0)))

        XCTAssertTrue(
            keyboard.waitForNonExistence(timeout: 5.0),
            "Dragging the content outside the weight field dismisses the keyboard."
        )
    }

    func testTappingWeightField_keepsKeyboard() {
        let app = XCUIApplication.launchedForTesting()
        addProgram(in: app, named: "Push Pull Legs")

        app.staticTexts["Push Pull Legs"].tap()
        app.buttons["Start Workout"].tap()
        app.textFields["Weight"].tap()

        let keyboard = app.keyboards.element

        XCTAssertTrue(keyboard.waitForExistence(timeout: 5.0), "Tapping the weight field shows the number keyboard.")
        XCTAssertFalse(keyboard.waitForNonExistence(timeout: 2.0), "Tapping the weight field leaves it focused.")
    }

    func testTappingStepper_dismissesWeightKeyboard() {
        let app = XCUIApplication.launchedForTesting()
        addProgram(in: app, named: "Push Pull Legs")

        app.staticTexts["Push Pull Legs"].tap()
        app.buttons["Start Workout"].tap()
        app.textFields["Weight"].tap()

        let keyboard = app.keyboards.element
        XCTAssertTrue(keyboard.waitForExistence(timeout: 5.0), "Tapping the weight field shows the number keyboard.")

        app.steppers["Reps: 10"].buttons["Increment"].tap()

        XCTAssertTrue(
            keyboard.waitForNonExistence(timeout: 5.0), "Tapping outside the weight field dismisses the keyboard."
        )
        XCTAssertTrue(app.steppers["Reps: 11"].exists, "The stepper still steps.")
    }

    func testTappingToggle_dismissesWeightKeyboard() {
        let app = XCUIApplication.launchedForTesting()
        addProgram(in: app, named: "Push Pull Legs")

        app.staticTexts["Push Pull Legs"].tap()
        app.buttons["Start Workout"].tap()
        completionButton(in: app).tap()
        app.textFields["Weight"].tap()

        let keyboard = app.keyboards.element
        XCTAssertTrue(keyboard.waitForExistence(timeout: 5.0), "Tapping the weight field shows the number keyboard.")

        let toggle = app.switches["Increase Next Time for Bench Press"]
        toggle.switches.element.tap()

        XCTAssertTrue(
            keyboard.waitForNonExistence(timeout: 5.0), "Tapping outside the weight field dismisses the keyboard."
        )
        XCTAssertEqual(toggle.value as? String, "1", "The exercise reminder turns on.")

        app.textFields["Weight"].tap()
        XCTAssertTrue(keyboard.waitForExistence(timeout: 5.0), "The weight field can regain focus.")

        toggle.coordinate(withNormalizedOffset: CGVector(dx: 0.2, dy: 0.5)).tap()
        XCTAssertTrue(keyboard.waitForNonExistence(timeout: 5.0), "Tapping the reminder label dismisses the keyboard.")
    }

    func testTappingKindCaption_dismissesWeightKeyboard() {
        let app = XCUIApplication.launchedForTesting()
        addProgram(in: app, named: "Push Pull Legs")

        app.staticTexts["Push Pull Legs"].tap()
        app.buttons["Start Workout"].tap()
        app.textFields["Weight"].tap()

        let keyboard = app.keyboards.element
        XCTAssertTrue(keyboard.waitForExistence(timeout: 5.0), "Tapping the weight field shows the number keyboard.")

        app.staticTexts["Working"].tap()
        XCTAssertTrue(
            keyboard.waitForNonExistence(timeout: 5.0), "Tapping outside the weight field dismisses the keyboard."
        )
    }

    // MARK: Private methods

    private func completionButton(in app: XCUIApplication, setNumber: Int = 1) -> XCUIElement {
        app.buttons["Bench Press, working set \(setNumber)"]
    }

    private func increaseTodayReminder(in app: XCUIApplication) -> XCUIElement {
        app.staticTexts["Increase today – flagged last time"]
    }

    private func addProgram(in app: XCUIApplication, named name: String, setCount: Int = 1) {
        app.buttons["Add Program"].tap()

        let nameField = app.textFields["Program Name"]
        nameField.tap()
        nameField.typeText(name)

        XCTAssertEqual(nameField.value as? String, name, "The program name is entered before adding its day.")

        app.buttons["Add Day"].tap()

        let dayLink = app.buttons["Untitled Day"]
        XCTAssertTrue(dayLink.waitForExistence(timeout: 5.0))
        dayLink.tap()

        let dayNameField = app.textFields["Day Name"]
        dayNameField.tap()
        dayNameField.typeText("Push")

        XCTAssertEqual(dayNameField.value as? String, "Push", "The day name is entered before adding its exercise.")

        app.buttons["Add Exercise"].tap()

        let exerciseLink = app.buttons["Untitled Exercise"]
        XCTAssertTrue(exerciseLink.waitForExistence(timeout: 5.0))
        exerciseLink.tap()

        let exerciseNameField = app.textFields["Exercise Name"]
        exerciseNameField.tap()
        exerciseNameField.typeText("Bench Press")

        let nameEntered = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "value == %@", "Bench Press"), object: exerciseNameField
        )
        wait(for: [nameEntered], timeout: 5.0)

        for index in 0..<setCount {
            app.buttons["Add Set"].tap()

            let percentage = app.textFields.matching(identifier: "Percent of Max").element(boundBy: index)
            XCTAssertTrue(percentage.waitForExistence(timeout: 5.0), "A working set is added by default.")
        }

        let exerciseBackButton = app
            .navigationBars["Bench Press"]
            .buttons
            .matching(NSPredicate(format: "identifier == %@ OR label == %@", "BackButton", "Push"))
            .element
        XCTAssertTrue(exerciseBackButton.waitForExistence(timeout: 5.0), "The exercise editor exposes its Back button.")

        exerciseBackButton.tap()
        XCTAssertTrue(
            app.navigationBars["Push"].waitForExistence(timeout: 5.0), "Back returns to the day editor."
        )

        let dayBackButton = app
            .navigationBars["Push"]
            .buttons
            .matching(NSPredicate(format: "identifier == %@ OR label == %@", "BackButton", name))
            .element
        XCTAssertTrue(dayBackButton.waitForExistence(timeout: 5.0), "The day editor exposes its Back button.")

        dayBackButton.tap()
        XCTAssertTrue(
            app.navigationBars[name].waitForExistence(timeout: 5.0), "Back returns to the program editor."
        )
        app.buttons["Done"].tap()

        XCTAssertTrue(app.staticTexts[name].waitForExistence(timeout: 5.0), "The saved program appears in the list.")
    }

}
