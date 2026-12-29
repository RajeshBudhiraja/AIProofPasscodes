import XCTest

final class PasscodeUITests: LockTestCase {
    let code = ["2", "8", "0", "5", "1", "9"]

    func testPasscodeCoversSheetsAndSurvivesRelaunch() {
        choose("Passcode")
        expect("Create a passcode")
        var layouts: Set<String> = []
        for digit in code {
            layouts.insert((0...9).map { "\(app.buttons["\($0)"].frame.origin)" }.joined())
            app.buttons[digit].tap()
        }
        XCTAssertGreaterThan(layouts.count, 4, "Keys should move after every tap")
        expect("Enter it again")
        tapKeys(code)
        expect("Savings goal")

        app.buttons["Open a sheet"].tap()
        expect("Secret sheet")
        XCUIDevice.shared.press(.home)
        app.activate()
        expect("Enter your passcode")
        let sheet = app.staticTexts["Secret sheet"]
        XCTAssertFalse(sheet.exists && sheet.isHittable)
        tapKeys(code)
        expect("Secret sheet")
        XCTAssertTrue(app.staticTexts["Secret sheet"].isHittable)

        relaunch()
        expect("Enter your passcode")
        tapKeys(code.reversed())
        expect("That’s not right. Try again.")
        XCTAssertFalse(app.staticTexts["Savings goal"].exists)
        tapKeys(code)
        expect("Savings goal")
    }
}

final class PinLengthUITests: LockTestCase {
    override var extraArguments: [String] { ["-pinLength", "4"] }

    func testFourDigitPin() {
        choose("Passcode")
        XCTAssertTrue(app.descendants(matching: .any)["0 of 4 entered"].waitForExistence(timeout: 5))
        tapKeys(["2", "8", "0", "5"])
        expect("Enter it again")
        tapKeys(["2", "8", "0", "5"])
        expect("Savings goal")
    }
}

final class ThrottleUITests: LockTestCase {
    func testFiveWrongTriesMeanWaiting() {
        let code = ["2", "8", "0", "5", "1", "9"]
        choose("Passcode")
        tapKeys(["1", "2", "3", "4", "5", "6"])
        expect("That’s too easy to guess. Try another.")
        tapKeys(code)
        expect("Enter it again")
        tapKeys(code)
        app.buttons["Lock now"].tap()
        for _ in 0..<5 {
            expect("Enter your passcode")
            XCTAssertTrue(app.descendants(matching: .any)["0 of 6 entered"].waitForExistence(timeout: 5))
            tapKeys(code.reversed())
        }
        let waiting = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Too many tries'")).firstMatch
        XCTAssertTrue(waiting.waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["2"].exists)
        relaunch()
        XCTAssertTrue(waiting.waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["2"].waitForExistence(timeout: 40))
        tapKeys(code)
        expect("Savings goal")
    }
}

final class ColorUITests: LockTestCase {
    func testColorsInOrder() {
        let red = "Red circle", yellow = "Yellow triangle", blue = "Teal drop"
        let secret = [red, red, red, yellow, blue, yellow]
        choose("Colors")
        tapKeys(secret)
        expect("Tap them again, in order")
        tapKeys([yellow, red, red, red, blue, yellow])
        expect("Those didn’t match. Start again.")
        tapKeys(secret)
        expect("Tap them again, in order")
        tapKeys(secret)
        expect("Savings goal")
        relaunch()
        expect("Tap your colors in order")
        tapKeys([yellow, red, red, red, blue, yellow])
        expect("That’s not right. Try again.")
        tapKeys(secret)
        expect("Savings goal")
    }
}

final class MazeUITests: LockTestCase {
    func testDrawnRouteUnlocks() throws {
        let route = ["Sun flag", "Bolt flag", "Moon flag", "Sun flag"]
        choose("Maze route")
        expect("Pick 4 to 8 flags")
        XCTAssertFalse(app.buttons["Finish route"].isEnabled)
        try draw(route, mazeFrame: mazeFrame())
        XCTAssertTrue(app.buttons["Finish route"].isEnabled)
        app.buttons["Finish route"].tap()
        expect("Draw the same route again")
        try draw(route, mazeFrame: mazeFrame())
        expect("Savings goal")
        relaunch()
        expect("Draw your route")
        try draw(route, mazeFrame: mazeFrame())
        expect("Savings goal")
    }

    /// The maze spans the screen width inside 16-point padding, just above its hint.
    private func mazeFrame() -> CGRect {
        let hint = app.staticTexts["Drag from the dot. Lift on a flag to pick it."].frame
        let side = min(app.frame.width - 32, 380)
        return CGRect(x: (app.frame.width - side) / 2, y: hint.minY - 20 - side, width: side, height: side)
    }
}
