import XCTest

final class FlowUITests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    func testFirstOpenWritesInTwoTapsAndReadsInTwo() {
        let app = launch()
        let message = ProcessInfo.processInfo.environment["GL_MULTILINE_TEST"] ?? "You found a yellow leaf.\nWe kept it by the window."
        write(message, in: app)
        wait(element(app, "notice.status"))
        tap(element(app, "tab.letters"))
        tap(firstLetter(app))
        wait(element(app, "read.body"))
        XCTAssertTrue(element(app, "read.body").label.contains("yellow leaf") ||
                      element(app, "read.body").label.contains(message.split(separator: "\n").first.map(String.init) ?? message))
    }

    func testPhotoAndNotificationDenialLeaveWritingAvailable() {
        let app = launch("-seed", "-photo-failure", "-notification-denied")
        tap(element(app, "write.photo"))
        tap(app.alerts.firstMatch.descendants(matching: .any).matching(identifier: "OK").firstMatch)
        write("Words without a photo.", in: app)
        tap(element(app, "write.reminder"))
        tap(element(app, "reminder.save"), in: app)
        tap(app.alerts.firstMatch.descendants(matching: .any).matching(identifier: "OK").firstMatch)
        tap(element(app, "tab.letters"))
        XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH %@", "Open on")).firstMatch.exists)
        tap(element(app, "tab.write"))
        wait(element(app, "letter.body"))
    }

    func testChildSwitchAndDraftRelaunch() {
        let id = UUID().uuidString
        let app = launch("-seed", id: id)
        tap(element(app, "letter.body"))
        element(app, "letter.body").typeText("Mia draft")
        tap(element(app, "child.1"))
        XCTAssertFalse((element(app, "letter.body").value as? String ?? "").contains("Mia draft"))
        element(app, "letter.body").typeText("Theo draft")
        tap(element(app, "child.0"))
        XCTAssertTrue((element(app, "letter.body").value as? String ?? "").contains("Mia draft"))
        XCUIDevice.shared.press(.home)
        app.activate()
        app.terminate()
        let reopened = launch("-seed", id: id, reset: false)
        XCTAssertTrue((element(reopened, "letter.body").value as? String ?? "").contains("Mia draft"))
        tap(element(reopened, "child.1"))
        XCTAssertTrue((element(reopened, "letter.body").value as? String ?? "").contains("Theo draft"))
    }

    func testOverflowChildWritesInTwoTapsAndTabsStayHittable() {
        let app = launch("-seed", "-many-children")
        let choices = element(app, "child.choices")
        wait(choices)
        let child = element(app, "child.6")
        for _ in 0..<5 where !child.isHittable { choices.swipeLeft() }
        assertTouchTarget(child)
        tap(child)
        wait(app.keyboards.firstMatch)
        let editor = element(app, "letter.body")
        editor.typeText("For Zoe, with love.")
        for key in ["tab.letters", "tab.receive", "write.save"] { assertTouchTarget(element(app, key)) }
        tap(element(app, "write.save"))
        wait(element(app, "notice.status"))
        tap(editor, in: app)
        wait(app.keyboards.firstMatch)
        tap(element(app, "tab.receive"))
        wait(element(app, "import.paste"))
    }

    func testEditChildAndBirthdayBrowsing() {
        let app = launch("-seed")
        tap(element(app, "tab.letters"))
        wait(element(app, "folder.age"))
        XCTAssertTrue(element(app, "folder.age").label.contains("2") && element(app, "folder.age").label.contains("3"))
        tap(element(app, "child.edit"))
        let field = element(app, "child.nickname")
        wait(field)
        field.coordinate(withNormalizedOffset: CGVector(dx: 0.97, dy: 0.5)).tap()
        field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 5) + "Mimi")
        tap(element(app, "child.save"), in: app)
        wait(element(app, "child.0"))
        XCTAssertTrue(element(app, "child.0").label.contains("Mimi"))
        tap(element(app, "child.edit"))
        tap(element(app, "child.clearBirthday"), in: app)
        tap(element(app, "child.save"), in: app)
        XCTAssertFalse(element(app, "folder.age").exists)
    }

    func testBookPreviewPDFAndPageImages() {
        let app = launch("-seed")
        tap(element(app, "write.recent.book"), in: app)
        wait(element(app, "book.page"))
        tap(element(app, "book.next"), in: app)
        XCTAssertTrue(element(app, "book.page").label.contains("2"))
        tap(element(app, "book.pdf"), in: app)
        wait(element(app, "share.requested"))
        tap(element(app, "book.images"), in: app)
        wait(element(app, "share.requested"))
    }

    func testNoBirthdayCanBeAddedFromHomeInThreeTapsAndRefreshesHistory() {
        let app = launch("-seed", "-no-birthday")
        XCTAssertFalse(element(app, "letter.age").exists)
        tap(element(app, "tab.letters"))
        let earlier = firstLetter(app)
        wait(earlier)
        XCTAssertFalse(earlier.label.contains("Written at"))
        tap(element(app, "tab.write"))
        let birthdayEntry = element(app, "write.child")
        assertTouchTarget(birthdayEntry)
        tap(birthdayEntry)
        tap(element(app, "child.birthday"))
        let date = app.descendants(matching: .any)
            .matching(NSPredicate(format: "label CONTAINS[c] %@ OR label CONTAINS[c] %@", "November 21", "21 November")).firstMatch
        tap(date)
        tap(element(app, "child.save"), in: app)
        wait(element(app, "letter.age"))
        tap(element(app, "tab.letters"))
        wait(element(app, "folder.age"))
        tap(firstLetter(app), in: app)
        wait(app.descendants(matching: .any)
            .matching(NSPredicate(format: "label CONTAINS %@", "Written at 2y")).firstMatch)
    }

    func testReminderFromHomeHasThreeTapPresetAndExplainsPastEighteen() {
        let app = launch("-seed")
        let reminder = element(app, "write.reminder")
        assertTouchTarget(reminder)
        tap(reminder)
        assertTouchTarget(element(app, "reminder.eighteen"))
        tap(element(app, "reminder.eighteen"))
        tap(element(app, "reminder.save"), in: app)
        wait(element(app, "write.reminder"))

        app.terminate()
        let adult = launch("-seed", "-adult")
        tap(element(adult, "write.reminder"))
        let preset = element(adult, "reminder.eighteen")
        wait(preset)
        XCTAssertFalse(preset.isEnabled)
        wait(element(adult, "reminder.eighteen.reason"))
    }

    func testLatestLetterSharesInOneTapAndEditsInThree() {
        let app = launch("-seed")
        tap(element(app, "write.recent.share"), in: app)
        assertTouchTarget(element(app, "write.recent.share"))
        wait(element(app, "share.requested"))
        tap(element(app, "write.recent.edit"), in: app)
        let editor = element(app, "edit.body")
        tap(editor)
        editor.typeText(" A memory we kept.")
        tap(element(app, "edit.save"), in: app)
        wait(element(app, "write.recent.edit"))
    }

    func testIncomingPreviewCanChangeChildAndAccept() {
        let app = launch("-seed")
        tap(element(app, "tab.receive"))
        tap(element(app, "import.paste"))
        wait(element(app, "incoming.body"))
        tap(element(app, "child.1"), in: app)
        XCTAssertTrue(element(app, "incoming.add").label.contains("Theo"))
        tap(element(app, "incoming.add"), in: app)
        wait(element(app, "notice.status"))
        tap(firstLetter(app))
        XCTAssertTrue(element(app, "read.body").label.contains("Grandma"))
    }

    func testNamedCodePreselectsRecipientAndSavesInThreeTaps() {
        let app = launch("-seed", "-active-theo")
        XCTAssertTrue(element(app, "child.1").isSelected)
        tap(element(app, "tab.receive"))
        tap(element(app, "import.paste"))
        let summary = element(app, "incoming.body")
        wait(summary)
        XCTAssertFalse(summary.label.contains("Love, Grandma"))
        let accept = element(app, "incoming.add")
        XCTAssertTrue(accept.label.contains("Mia"))
        assertTouchTarget(accept)
        tap(accept, in: app)
        wait(element(app, "notice.status"))
    }

    func testAttachmentUsesSamePreviewAndKeepsImage() {
        let app = launch("-seed", "-fixture-file")
        tap(element(app, "tab.receive"))
        tap(element(app, "import.file"))
        wait(element(app, "incoming.body"))
        tap(element(app, "incoming.expand"), in: app)
        let full = element(app, "incoming.body.full")
        wait(full)
        XCTAssertTrue(full.label.contains("Love, Grandma"))
        wait(element(app, "incoming.attachment"))
        tap(element(app, "incoming.add"), in: app)
        wait(element(app, "notice.status"))
    }

    func testRestorePreviewMergesWithoutDuplicatingLetters() {
        let app = launch("-seed", "-expired", "-fixture-restore")
        tap(element(app, "write.settings"))
        tap(element(app, "settings.restore"), in: app)
        tap(element(app, "settings.merge"), in: app)
        wait(element(app, "notice.status"))
        XCTAssertTrue(element(app, "notice.status").label.contains("Backup merged"))
        tap(element(app, "nav.back"))
        tap(element(app, "tab.letters"))
        XCTAssertTrue(element(app, "Letters: 10").exists)
    }

    func testFreeBookAllowsOnePDFAndOneImageExportBeforeUpgrade() {
        let app = launch("-seed", "-expired")
        tap(element(app, "tab.letters"))
        let book = element(app, "folder.book")
        let preview = element(app, "book.preview.image")
        let pdf = element(app, "book.pdf")
        let images = element(app, "book.images")
        let share = element(app, "share.requested")
        let upgrade = element(app, "paywall.restore")
        let back = element(app, "nav.back")
        tap(book)
        wait(element(app, "Sample book"))
        wait(preview)
        tap(pdf, in: app)
        wait(share)
        XCTAssertFalse(app.alerts.firstMatch.exists)

        tap(back)
        tap(book)
        wait(preview)
        XCTAssertFalse(share.exists)
        tap(images, in: app)
        wait(share)
        XCTAssertFalse(app.alerts.firstMatch.exists)

        tap(pdf, in: app)
        wait(upgrade)
        tap(back)
        tap(images, in: app)
        wait(upgrade)
    }

    func testDeletedLetterCanBeUndone() {
        let app = launch()
        write("A walk after the rain.", in: app)
        wait(element(app, "notice.status"))
        tap(element(app, "tab.letters"))
        tap(firstLetter(app))
        tap(element(app, "read.delete"), in: app)
        tap(element(app, "letter.undo"))
        tap(firstLetter(app))
        wait(element(app, "read.body"))
        XCTAssertTrue(element(app, "read.body").label.contains("after the rain"))
    }

    func testFreeFamilySendingAndOneBackupPreserveOldLetterEditing() {
        let app = launch("-seed", "-expired", "-active-theo")
        tap(element(app, "write.family"), in: app)
        let body = element(app, "family.body")
        wait(app.keyboards.firstMatch)
        body.typeText("For many days to come.")
        tap(element(app, "family.share"), in: app)
        wait(element(app, "share.requested"))
        tap(element(app, "nav.back"))
        tap(element(app, "tab.letters"))
        tap(firstLetter(app))
        wait(element(app, "read.body"))
        tap(element(app, "read.edit"), in: app)
        wait(element(app, "edit.body"))
        tap(element(app, "nav.back"))
        tap(element(app, "nav.back"))
        tap(element(app, "child.1"))
        tap(element(app, "tab.write"))
        wait(element(app, "letter.body"))
        XCTAssertTrue(element(app, "child.0").isSelected)
        tap(element(app, "write.settings"))
        tap(element(app, "settings.backup"), in: app)
        wait(element(app, "share.requested"))
        XCTAssertFalse(app.alerts.firstMatch.exists)
        tap(element(app, "settings.backup"), in: app)
        wait(element(app, "paywall.restore"))
    }

    func testFamilyLetterWithPhotoAndSignatureSharesInThreeTapsFromHome() {
        let app = launch("-seed", "-family-photo")
        tap(element(app, "write.family"), in: app)
        wait(app.keyboards.firstMatch)
        element(app, "family.body").typeText("Here is a moment I saved for you.")
        tap(element(app, "family.photo"), in: app)
        wait(element(app, "family.attachment"))
        let sender = element(app, "family.sender")
        sender.typeText("Grandma")
        XCTAssertEqual(sender.value as? String, "Grandma")
        tap(element(app, "family.share"))
        wait(element(app, "share.requested"))
    }

    func testExpiredBootStartsOnFreeChildAndBouncesAtExistingLetterLimit() {
        let app = launch("-seed", "-expired", "-active-theo")
        XCTAssertTrue(element(app, "child.0").isSelected)
        tap(element(app, "write.save"))
        wait(element(app, "paywall.restore"))
        XCTAssertFalse(app.alerts.firstMatch.exists)
    }

    func testPaidFixtureAndRestoreAction() {
        let app = launch("-seed", "-expired", "-purchased")
        tap(element(app, "child.1"))
        wait(app.keyboards.firstMatch)
        element(app, "letter.body").typeText("A letter for Theo with Premium.")
        tap(element(app, "write.save"))
        wait(element(app, "notice.status"))
        tap(element(app, "write.settings"))
        tap(element(app, "settings.purchaseRestore"), in: app)
        wait(element(app, "notice.status"))
        XCTAssertTrue(element(app, "notice.status").label.contains("Premium unlocked"))
    }

    func testNewInstallShowsPremiumOfferOnceAndCanContinueFree() {
        let id = UUID().uuidString
        let app = launch("-show-intro-paywall", id: id)
        wait(element(app, "paywall.buy"))
        tap(element(app, "paywall.close"))
        wait(element(app, "tab.write"))
        write("My first letter.", in: app)
        wait(element(app, "notice.status"))
        app.terminate()
        let reopened = launch("-show-intro-paywall", id: id, reset: false)
        wait(element(reopened, "tab.write"))
        XCTAssertFalse(element(reopened, "paywall.close").exists)
    }

    func testNewFreeInstallCanWriteFiveLettersAndSixthGoesStraightToPremium() {
        let app = launch()
        for number in 1...5 {
            let message = "Letter \(number)."
            write(message, in: app)
            wait(element(app, "notice.status"))
            let cleared = XCTNSPredicateExpectation(
                predicate: NSPredicate(format: "NOT value CONTAINS %@", message), object: element(app, "letter.body"))
            XCTAssertEqual(XCTWaiter.wait(for: [cleared], timeout: 12), .completed)
        }
        tap(element(app, "write.save"))
        wait(element(app, "paywall.restore"))
        XCTAssertFalse(app.alerts.firstMatch.exists)
    }

    func testLegacyAndPurchasedInstallSkipFirstOpenOffer() {
        let old = launch("-legacy", "-show-intro-paywall")
        wait(element(old, "tab.write"))
        XCTAssertFalse(element(old, "paywall.close").exists)
        old.terminate()
        let purchased = launch("-purchased", "-show-intro-paywall")
        wait(element(purchased, "tab.write"))
        XCTAssertFalse(element(purchased, "paywall.close").exists)
    }

    func testThemeAllowanceStaysUsedAfterRelaunch() {
        let id = UUID().uuidString
        let app = launch(id: id)
        tap(element(app, "write.settings"))
        let rose = element(app, "theme.rose")
        tap(rose, in: app)
        let selected = XCTNSPredicateExpectation(predicate: NSPredicate(format: "selected == true"),
                                                  object: rose)
        XCTAssertEqual(XCTWaiter.wait(for: [selected], timeout: 12), .completed)
        XCTAssertFalse(app.alerts.firstMatch.exists)
        app.terminate()
        let reopened = launch(id: id, reset: false)
        tap(element(reopened, "write.settings"))
        tap(element(reopened, "theme.sage"), in: reopened)
        wait(element(reopened, "paywall.restore"))
    }

    func testMilestoneShareAndRatingAfterThirdDay() {
        let app = launch("-seed", "-nine", "-review")
        write("A tenth little moment.", in: app)
        wait(element(app, "review.requested"))
        tap(element(app, "milestone.tenth"), in: app)
        let toggle = element(app, "card.nickname")
        wait(toggle)
        XCTAssertEqual(toggle.value as? String, "0")
        tap(toggle, in: app)
        XCTAssertEqual(toggle.value as? String, "1")
        tap(element(app, "card.share"), in: app)
        wait(element(app, "share.requested"))
    }

    func testStoreEnglish() { store(language: "en", locale: "en_US") }
    func testStoreSimplified() { store(language: "zh-Hans", locale: "zh_CN") }
    func testStoreTraditional() { store(language: "zh-Hant", locale: "zh_TW") }

    func testPaywallScreenshot() {
        let app = launch("-seed", "-paywall", language: "zh-Hans", locale: "zh_CN")
        wait(element(app, "paywall.buy"))
        shot("paid-01-paywall")
    }

    private func store(language: String, locale: String) {
        let app = launch("-seed", "-screenshots", language: language, locale: locale)
        wait(element(app, "letter.photo"))
        shot("store-\(language)-01-write")
        tap(element(app, "tab.letters"))
        wait(element(app, "folder.age"))
        shot("store-\(language)-02-letters")
        tap(firstLetter(app), in: app)
        wait(element(app, "read.body"))
        wait(element(app, "letter.photo"))
        shot("store-\(language)-03-read")
        tap(element(app, "nav.back"))
        tap(element(app, "folder.book"))
        wait(element(app, "book.page"))
        wait(element(app, "book.preview.image"))
        shot("store-\(language)-04-book")
        tap(element(app, "nav.back"))
        tap(element(app, "tab.receive"))
        tap(element(app, "import.paste"))
        wait(element(app, "incoming.body"))
        shot("store-\(language)-05-import")
        tap(element(app, "nav.back"))
        tap(element(app, "tab.write"))
        tap(element(app, "write.reminder"))
        for key in ["reminder.birthday", "reminder.eighteen", "reminder.graduation", "reminder.selectedDay"] {
            wait(element(app, key))
        }
        shot("store-\(language)-06-reminder")
    }

    @discardableResult
    private func launch(_ flags: String..., language: String = "en", locale: String = "en_US",
                        id: String = UUID().uuidString, reset: Bool = true) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing", "-AppleLanguages", "(\(language))", "-AppleLocale", locale] + flags
        if !flags.contains("-show-intro-paywall") { app.launchArguments.append("-skip-intro-paywall") }
        if reset { app.launchArguments.append("-reset") }
        app.launchEnvironment["GL_TEST_ID"] = id
        app.launch()
        if !flags.contains("-paywall") && !flags.contains("-show-intro-paywall") { wait(element(app, "tab.write")) }
        return app
    }

    private func firstLetter(_ app: XCUIApplication) -> XCUIElement {
        element(app, "letter.row")
    }

    private func element(_ app: XCUIApplication, _ identifier: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: identifier).firstMatch
    }

    private func assertTouchTarget(_ element: XCUIElement, file: StaticString = #filePath, line: UInt = #line) {
        wait(element, file: file, line: line)
        XCTAssertTrue(element.isHittable, "\(element)", file: file, line: line)
        XCTAssertGreaterThanOrEqual(element.frame.width, 44, file: file, line: line)
        XCTAssertGreaterThanOrEqual(element.frame.height, 44, file: file, line: line)
    }

    private func write(_ text: String, in app: XCUIApplication) {
        let editor = element(app, "letter.body")
        tap(editor)
        editor.typeText(text)
        tap(element(app, "write.save"))
    }

    private static var lastTap = "none"

    private func wait(_ element: XCUIElement, file: StaticString = #filePath, line: UInt = #line) {
        guard !element.waitForExistence(timeout: 12) else { return }
        let screen = XCUIApplication().debugDescription.split(separator: "\n")
            .filter { $0.contains("identifier") || $0.contains("StaticText") || $0.contains("Alert") || $0.contains("Sheet") }
            .map { String($0.trimmingCharacters(in: .whitespaces).prefix(110)) }.suffix(45).joined(separator: " ¦ ")
        XCTFail("\(element) missing; last tap: \(Self.lastTap); screen: \(screen)", file: file, line: line)
    }

    private func tap(_ element: XCUIElement, in app: XCUIApplication? = nil,
                     file: StaticString = #filePath, line: UInt = #line) {
        if let app {
            for _ in 0..<5 where !element.waitForExistence(timeout: 3) { app.swipeUp() }
            wait(element, file: file, line: line)
            for _ in 0..<4 where !element.isHittable { app.swipeUp() }
            let save = app.descendants(matching: .any).matching(identifier: "write.save").firstMatch
            let bar = save.exists && element.identifier != "write.save" ? save
                : app.descendants(matching: .any).matching(identifier: "tab.write").firstMatch
            for _ in 0..<4 where bar.exists && element.exists && element.frame.maxY > bar.frame.minY - 8 {
                let w = app.windows.firstMatch
                w.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.6))
                    .press(forDuration: 0.05, thenDragTo: w.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.35)))
            }
        } else {
            wait(element, file: file, line: line)
        }
        XCTAssertTrue(element.isHittable, "\(element)", file: file, line: line)
        let ui = XCUIApplication()
        let tabWrite = ui.descendants(matching: .any).matching(identifier: "tab.write").firstMatch.frame
        Self.lastTap = "\(element.identifier) frame=\(element.frame) tabBar=\(ui.tabBars.firstMatch.exists ? ui.tabBars.firstMatch.frame : .zero) "
            + "tab.write=\(tabWrite) window=\(ui.windows.firstMatch.frame) "
            + "keyboard=\(ui.keyboards.firstMatch.exists)"
        element.tap()
    }

    private func shot(_ title: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = title
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
