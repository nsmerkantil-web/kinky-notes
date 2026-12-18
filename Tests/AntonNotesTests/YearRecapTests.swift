import Foundation
import Testing
@testable import AntonNotes

@Test func recapUsesCurrentYearSavedDurationsAndStableFolderRanking() {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(secondsFromGMT: 0)!
    func date(_ year: Int, _ month: Int, _ day: Int) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: 12))!
    }
    var first = Meeting(title: "One", folder: "Design", date: date(2026, 11, 2))
    first.job = ProcessingJob(stage: "Done", duration: 125)
    var second = Meeting(title: "Two", folder: "Design", date: date(2026, 11, 2))
    second.job = ProcessingJob(stage: "Done", duration: 59)
    var invalid = Meeting(title: "Three", folder: "Personal", date: date(2026, 11, 3))
    invalid.job = ProcessingJob(stage: "Done", duration: .nan)
    let old = Meeting(title: "Old", date: date(2025, 11, 2))
    let future = Meeting(title: "Future", date: date(2026, 12, 31))
    let recap = YearRecap(meetings: [first, second, invalid, old, future], now: date(2026, 12, 4), calendar: calendar)
    #expect(recap.notes == 3)
    #expect(recap.recordings == 2)
    #expect(recap.minutes == 3)
    #expect(recap.activeDays == 2)
    #expect(recap.firstDate == first.date && recap.lastDate == invalid.date)
    #expect(recap.busiestMinutes == 3)
    #expect(recap.longestTitle == "One" && recap.longestMinutes == 2)
    #expect(recap.weekdays == [2, 1, 0, 0, 0, 0, 0])
    #expect(recap.folders.first?.name == "Design")
    #expect(recap.folders.first?.count == 2)
}

@Test func emptyRecapHasNoInventedStatistics() {
    let recap = YearRecap(meetings: [])
    #expect(recap.notes == 0 && recap.minutes == 0 && recap.recordings == 0)
    #expect(recap.activeDays == 0 && recap.folders.isEmpty)
    #expect(recap.weekdays == Array(repeating: 0, count: 7))
    #expect(recap.firstDate == nil && recap.lastDate == nil && recap.busiestDate == nil)
    #expect(recap.longestTitle == nil && recap.longestMinutes == 0)
}
