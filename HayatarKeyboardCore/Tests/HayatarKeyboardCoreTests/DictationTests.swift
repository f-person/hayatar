import XCTest
@testable import HayatarKeyboardCore

final class DictationTests: XCTestCase {
    /// A field's text before the caret, changed the way the keyboard carries an edit out.
    private func apply(_ edit: TextEdit, to field: inout String) {
        field.removeLast(edit.deletions)
        field += edit.insertion
    }

    func testFirstWordsOfAnEmptyFieldLoseTheirSpace() {
        var writer = DictationWriter(), field = ""
        apply(writer.show(unfinished: " բարև", after: field), to: &field)
        XCTAssertEqual(field, "բարև")
    }

    func testWordsAfterTextKeepTheirSpaceAndAfterASpaceLoseIt() {
        var writer = DictationWriter(), field = "Ասա"
        apply(writer.show(unfinished: " բարև", after: field), to: &field)
        XCTAssertEqual(field, "Ասա բարև")

        writer = DictationWriter()
        field = "Ասա "
        apply(writer.show(unfinished: " բարև", after: field), to: &field)
        XCTAssertEqual(field, "Ասա բարև")
    }

    func testANewReadingChangesOnlyWhereItDiffers() {
        var writer = DictationWriter(), field = ""
        apply(writer.show(unfinished: " բարև ձեզ", after: field), to: &field)
        let edit = writer.show(unfinished: " բարև ձեր", after: field)
        XCTAssertEqual(edit, TextEdit(deletions: 1, insertion: "ր"))
        apply(edit, to: &field)
        XCTAssertEqual(field, "բարև ձեր")
    }

    func testTheSameReadingAgainChangesNothing() {
        var writer = DictationWriter(), field = ""
        apply(writer.show(unfinished: " բարև", after: field), to: &field)
        XCTAssertTrue(writer.show(unfinished: " բարև", after: field).isEmpty)
    }

    func testSettledWordsTakeTheUnfinishedOnesPlaceAndTheNextOnesFollow() {
        var writer = DictationWriter(), field = ""
        apply(writer.show(unfinished: " բարև ձեզ", after: field), to: &field)
        apply(writer.settle(" Բարև ձեզ։", after: field), to: &field)
        XCTAssertEqual(field, "Բարև ձեզ։")
        XCTAssertEqual(writer.unfinished, "")
        apply(writer.show(unfinished: " ինչպես", after: field), to: &field)
        XCTAssertEqual(field, "Բարև ձեզ։ ինչպես")
    }

    func testSettlingWithNothingUnfinishedOnlyAdds() {
        var writer = DictationWriter()
        XCTAssertEqual(writer.settle(" Բարև։", after: "Ողջույն։"), TextEdit(deletions: 0, insertion: " Բարև։"))
    }

    func testAShorterReadingTakesTheRestAway() {
        var writer = DictationWriter(), field = ""
        apply(writer.show(unfinished: " բարև ձեզ", after: field), to: &field)
        apply(writer.show(unfinished: "", after: field), to: &field)
        XCTAssertEqual(field, "")
    }

    func testTextTheUserChangedIsLeftAlone() {
        var writer = DictationWriter(), field = ""
        apply(writer.show(unfinished: " բարև", after: field), to: &field)
        field = "բարև!"
        let edit = writer.show(unfinished: " բարև ձեզ", after: field)
        XCTAssertEqual(edit, TextEdit(deletions: 0, insertion: " բարև ձեզ"))
    }

    func testAFieldThatReportsOnlyItsEndStillHasItsUnfinishedWordsChanged() {
        var writer = DictationWriter(), field = ""
        apply(writer.show(unfinished: " մեկ երկու երեք", after: field), to: &field)
        let edit = writer.show(unfinished: " մեկ երկու երեքը", after: "երկու երեք")
        XCTAssertEqual(edit, TextEdit(deletions: 0, insertion: "ը"))
    }

    func testAnEmojiCountsAsOneCharacterToTakeAway() {
        var writer = DictationWriter(), field = ""
        apply(writer.show(unfinished: " լավ 👍🏽", after: field), to: &field)
        XCTAssertEqual(writer.show(unfinished: " լավ է", after: field), TextEdit(deletions: 1, insertion: "է"))
    }
}
