import XCTest
@testable import Caffeinated

final class DurationParserTests: XCTestCase {
    func testPlainSeconds() {
        XCTAssertEqual(DurationParser.parse("90"), 90)
    }

    func testUnits() {
        XCTAssertEqual(DurationParser.parse("90s"), 90)
        XCTAssertEqual(DurationParser.parse("15m"), 900)
        XCTAssertEqual(DurationParser.parse("2h"), 7200)
        XCTAssertEqual(DurationParser.parse("1h30m"), 5400)
        XCTAssertEqual(DurationParser.parse("1.5h"), 5400)
    }

    func testIndefinite() {
        XCTAssertNil(DurationParser.parse("indefinite"))
        XCTAssertTrue(DurationParser.isIndefinite("indefinite"))
        XCTAssertTrue(DurationParser.isValid("indefinite"))
    }

    func testInvalid() {
        XCTAssertNil(DurationParser.parse(""))
        XCTAssertNil(DurationParser.parse("abc"))
        XCTAssertNil(DurationParser.parse("1h30"))
        XCTAssertNil(DurationParser.parse("-5m"))
        XCTAssertFalse(DurationParser.isValid("soon"))
    }
}

final class CommandParsingTests: XCTestCase {
    func testStartWithDurationAndFlags() {
        let command = Command.parse(
            arguments: ["on", "2h", "--system-only", "--closed-lid"])
        guard case .start(let duration, let mode, let closedLid)? = command
        else { return XCTFail("expected start command") }
        XCTAssertEqual(duration, 7200)
        XCTAssertEqual(mode, .systemOnly)
        XCTAssertEqual(closedLid, true)
    }

    func testVerbs() {
        guard case .stop? = Command.parse(arguments: ["off"]) else {
            return XCTFail("expected stop")
        }
        guard case .toggle? = Command.parse(arguments: ["toggle"]) else {
            return XCTFail("expected toggle")
        }
        XCTAssertNil(Command.parse(arguments: ["bogus"]))
        XCTAssertNil(Command.parse(arguments: ["on", "soon"]))
    }

    func testURLRoundTrip() {
        let command = Command.start(duration: 1800, mode: .systemOnly,
                                    closedLid: true)
        guard let url = command.url,
              case .start(let duration, let mode, let closedLid)? =
                Command.parse(url: url)
        else { return XCTFail("URL round trip failed") }
        XCTAssertEqual(duration, 1800)
        XCTAssertEqual(mode, .systemOnly)
        XCTAssertEqual(closedLid, true)
    }
}

final class ScheduleTriggerTests: XCTestCase {
    private func date(weekday: Int, hour: Int) -> Date {
        // 2026-12-20 is a Sunday; offset to the requested weekday.
        var components = DateComponents()
        components.year = 2026
        components.month = 12
        components.day = 19 + weekday  // weekday 1 -> Dec 20 (Sun)
        components.hour = hour
        return Calendar.current.date(from: components)!
    }

    func testWeekdayWindow() {
        // Mon-Fri 9-17.
        XCTAssertTrue(Triggers.scheduleIsActive(
            startHour: 9, endHour: 17, weekdays: [2, 3, 4, 5, 6],
            now: date(weekday: 2, hour: 10)))
        XCTAssertFalse(Triggers.scheduleIsActive(
            startHour: 9, endHour: 17, weekdays: [2, 3, 4, 5, 6],
            now: date(weekday: 2, hour: 18)))
        XCTAssertFalse(Triggers.scheduleIsActive(
            startHour: 9, endHour: 17, weekdays: [2, 3, 4, 5, 6],
            now: date(weekday: 1, hour: 10)))
    }

    func testOvernightWindow() {
        // Fri 22:00 -> Sat 6:00.
        XCTAssertTrue(Triggers.scheduleIsActive(
            startHour: 22, endHour: 6, weekdays: [6],
            now: date(weekday: 6, hour: 23)))
        XCTAssertTrue(Triggers.scheduleIsActive(
            startHour: 22, endHour: 6, weekdays: [6],
            now: date(weekday: 7, hour: 3)))
        XCTAssertFalse(Triggers.scheduleIsActive(
            startHour: 22, endHour: 6, weekdays: [6],
            now: date(weekday: 7, hour: 23)))
        XCTAssertFalse(Triggers.scheduleIsActive(
            startHour: 22, endHour: 6, weekdays: [6],
            now: date(weekday: 6, hour: 12)))
    }
}

final class FormattingTests: XCTestCase {
    func testFormatDuration() {
        XCTAssertEqual(formatDuration(45), "45s")
        XCTAssertEqual(formatDuration(12 * 60), "12m")
        XCTAssertEqual(formatDuration(65 * 60), "1h 05m")
    }

    func testFormatCountdown() {
        XCTAssertEqual(formatCountdown(12 * 60), "12m")
        XCTAssertEqual(formatCountdown(65 * 60), "1:05")
    }
}
