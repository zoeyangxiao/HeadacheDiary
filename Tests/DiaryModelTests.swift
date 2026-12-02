import Foundation

@main
struct DiaryModelTests {
    static func main() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let file = directory.appendingPathComponent("entries.json")
        defer { try? FileManager.default.removeItem(at: directory) }

        let empty = try DiaryFile.load(from: file)
        assert(empty == DiaryData())
        let now = Date()
        var recent = HeadacheEntry()
        recent.startedAt = now.addingTimeInterval(-60)
        recent.severity = 7
        recent.medication = "记录的药物"
        recent.relief = "原有缓解方式及效果"
        recent.location = "原有文字部位"
        recent.symptoms = "原有症状描述"
        recent.triggers = "原有诱因描述"
        var old = HeadacheEntry()
        old.startedAt = now.addingTimeInterval(-31 * 24 * 60 * 60)
        old.severity = 3
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try JSONEncoder().encode([recent, old]).write(to: file)
        var diary = try DiaryFile.load(from: file)
        assert(diary.entries == [recent, old] && diary.activeStartedAt == nil)
        assert(diary.entries[0].painAreas == nil && diary.entries[0].location == "原有文字部位")
        assert(diary.entries[0].effectiveEndAt == recent.startedAt)
        assert(diary.entries[0].selectedSymptoms == nil && diary.entries[0].selectedTriggers == nil)
        assert(diary.entries[0].selectedMedications == nil && diary.entries[0].selectedReliefMethods == nil)
        diary.entries[0].selectedSymptoms = ["恶心", "畏光"]
        diary.entries[0].selectedTriggers = ["睡眠不足", "压力或紧张"]
        diary.entries[0].selectedMedications = ["布洛芬", "舒马曲普坦", "瑞美吉泮"]
        diary.entries[0].selectedReliefMethods = ["安静休息", "冷敷"]
        diary.entries[0].togglePainArea(.foreheadLeft)
        diary.entries[0].togglePainArea(.occipitalRight)
        assert(diary.entries[0].painAreas == [.foreheadLeft, .occipitalRight])
        diary.entries[0].togglePainArea(.foreheadLeft)
        assert(diary.entries[0].painAreas == [.occipitalRight])

        try diary.start(at: now)
        try DiaryFile.save(diary, to: file)
        diary = try DiaryFile.load(from: file)
        assert(diary.activeStartedAt == now)
        assert(diary.entries[0].selectedSymptoms == ["恶心", "畏光"])
        assert(diary.entries[0].selectedTriggers == ["睡眠不足", "压力或紧张"])
        assert(diary.entries[0].selectedMedications == ["布洛芬", "舒马曲普坦", "瑞美吉泮"])
        assert(diary.entries[0].selectedReliefMethods == ["安静休息", "冷敷"])
        assert(diary.entries[0].medication == "记录的药物" && diary.entries[0].relief == "原有缓解方式及效果")
        assert(diary.entries[0].symptoms == "原有症状描述" && diary.entries[0].triggers == "原有诱因描述")
        diary.entries[0].selectedSymptoms = []
        diary.entries[0].selectedTriggers = ["压力或紧张"]
        diary.entries[0].selectedMedications = []
        diary.entries[0].selectedReliefMethods = ["冷敷"]
        do {
            try diary.start(at: now)
            fatalError("Starting twice must fail")
        } catch DiaryTimerError.alreadyStarted {}
        do {
            try diary.finish(at: now.addingTimeInterval(-1))
            fatalError("A backwards clock must not finish the timer")
        } catch DiaryTimerError.clockMovedBackwards {}
        assert(diary.activeStartedAt == now && diary.entries.count == 2)
        try diary.finish(at: now.addingTimeInterval(125))
        assert(diary.activeStartedAt == nil && diary.entries.count == 3)
        let timed = diary.entries[2]
        assert(timed.startedAt == now && timed.durationMinutes == 2 && timed.durationSeconds == 125)
        assert(timed.endedAt == now.addingTimeInterval(125) && timed.elapsedSeconds == 125)
        assert(timed.needsDetails == true && timed.severity == nil)
        try DiaryFile.save(diary, to: file)
        let loaded = try DiaryFile.load(from: file)
        assert(loaded == diary)
        assert(loaded.entries[0].selectedSymptoms == [] && loaded.entries[0].selectedTriggers == ["压力或紧张"])
        assert(loaded.entries[0].selectedMedications == [] && loaded.entries[0].selectedReliefMethods == ["冷敷"])
        assert(loaded.entries[0].medication == "记录的药物" && loaded.entries[0].relief == "原有缓解方式及效果")
        assert(loaded.entries[0].symptoms == "原有症状描述" && loaded.entries[0].triggers == "原有诱因描述")
        do {
            try diary.finish(at: now)
            fatalError("Finishing twice must fail")
        } catch DiaryTimerError.notStarted {}
        assert(DiaryStatistics.entriesInLast30Days([recent, old], now: now) == [recent])
        assert(DiaryStatistics.averageSeverity([recent, old, timed]) == 5)
        assert(DiaryStatistics.averageSeverity([timed]) == nil)
        assert(DiaryStatistics.averageSeverity([]) == nil)

        var legacy = HeadacheEntry()
        legacy.startedAt = now
        legacy.durationMinutes = 90
        assert(legacy.effectiveEndAt == now.addingTimeInterval(5400))
        try legacy.setInterval(start: now, end: now.addingTimeInterval(3661))
        assert(legacy.endedAt == now.addingTimeInterval(3661) && legacy.elapsedSeconds == 3661)
        do {
            try legacy.setInterval(start: now, end: now.addingTimeInterval(-1))
            fatalError("An end before the start must fail")
        } catch DiaryTimerError.endBeforeStart {}
        assert(legacy.elapsedSeconds == 3661)

        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        func date(_ year: Int, _ month: Int, _ day: Int, _ hour: Int = 0) -> Date {
            calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour))!
        }
        var december = HeadacheEntry()
        try december.setInterval(start: date(2025, 12, 31, 23), end: date(2026, 1, 1, 1))
        var january = HeadacheEntry()
        january.startedAt = date(2026, 1, 10)
        var previousYear = HeadacheEntry()
        previousYear.startedAt = date(2025, 1, 31)
        var boundary = HeadacheEntry()
        boundary.startedAt = date(2026, 1, 1)
        let statisticsDiary = DiaryData(entries: [december, january, previousYear, boundary], activeStartedAt: date(2026, 1, 20))
        let monthly = DiaryStatistics.monthlyCounts(statisticsDiary, now: date(2026, 1, 25), calendar: calendar)
        assert(monthly.count == 12 && monthly.first?.month == date(2025, 2, 1))
        assert(monthly[10].month == date(2025, 12, 1) && monthly[10].count == 1)
        assert(monthly[11].month == date(2026, 1, 1) && monthly[11].count == 3)
        assert(monthly[0].count == 0)
        assert(DiaryStatistics.startDates(statisticsDiary).filter { calendar.isDate($0, inSameDayAs: date(2026, 1, 1)) }.count == 1)

        let decemberSegments = DiaryStatistics.daySegments(statisticsDiary, on: date(2025, 12, 31), now: date(2026, 1, 25), calendar: calendar)
        assert(decemberSegments.count == 1)
        assert(decemberSegments[0].arcs[0].startFraction == 23.0 / 24 && decemberSegments[0].arcs[0].endFraction == 1)
        let januarySegments = DiaryStatistics.daySegments(statisticsDiary, on: date(2026, 1, 1), now: date(2026, 1, 25), calendar: calendar)
        assert(januarySegments.count == 2)
        assert(januarySegments[0].start == date(2026, 1, 1) && januarySegments[0].end == date(2026, 1, 1, 1))
        assert(januarySegments[0].arcs[0].startFraction == 0 && januarySegments[0].arcs[0].endFraction == 1.0 / 24)

        var allDay = HeadacheEntry()
        try allDay.setInterval(start: date(2026, 1, 2), end: date(2026, 1, 4))
        var morning = HeadacheEntry()
        try morning.setInterval(start: date(2026, 1, 3, 6), end: date(2026, 1, 3, 12))
        var instant = HeadacheEntry()
        try instant.setInterval(start: date(2026, 1, 3, 18), end: date(2026, 1, 3, 18))
        let calendarDiary = DiaryData(entries: [instant, morning, allDay], activeStartedAt: date(2026, 1, 3, 20))
        let segments = DiaryStatistics.daySegments(calendarDiary, on: date(2026, 1, 3), now: date(2026, 1, 3, 21), calendar: calendar)
        assert(segments.count == 4 && Set(segments.map(\.id)).count == 4)
        assert(segments[0].arcs[0].startFraction == 0 && segments[0].arcs[0].endFraction == 1)
        assert(segments[1].arcs[0].startFraction == 0.25 && segments[1].arcs[0].endFraction == 0.5)
        assert(segments[2].start == segments[2].end && segments[2].arcs[0].startFraction == 0.75)
        assert(segments[3].id == "ongoing" && segments[3].end == date(2026, 1, 3, 21))
        assert(DiaryStatistics.daySegments(DiaryData(entries: [allDay]), on: date(2026, 1, 4), now: date(2026, 1, 5), calendar: calendar).isEmpty)
        let exportRange = try DiaryStatistics.dateRange(from: date(2026, 1, 3, 12), through: date(2026, 1, 3), calendar: calendar)
        assert(exportRange.start == date(2026, 1, 3) && exportRange.end == date(2026, 1, 4))
        assert(DiaryStatistics.episodes(calendarDiary, overlapping: exportRange, now: date(2026, 1, 3, 21)).map(\.id) == segments.map(\.id))
        do {
            _ = try DiaryStatistics.dateRange(from: date(2026, 1, 4), through: date(2026, 1, 3), calendar: calendar)
            fatalError("A reversed export range must fail")
        } catch DiaryReportError.invalidRange {}

        let scores: [Int?] = (0...10).map { Optional.some($0) } + [nil]
        let scoredEntries = scores.map { score -> HeadacheEntry in
            var entry = HeadacheEntry()
            entry.startedAt = date(2026, 1, 3, 6)
            entry.endedAt = date(2026, 1, 3, 7)
            entry.severity = score
            return entry
        }
        var recordFilter = DiaryRecordFilter()
        func checkFilter(_ entries: [HeadacheEntry], _ expected: [HeadacheEntry]) throws {
            let actual = try recordFilter.apply(to: entries, calendar: calendar)
            assert(actual == expected)
        }
        try checkFilter(scoredEntries, scoredEntries)
        assert(!recordFilter.isActive)
        try checkFilter([], [])
        for (index, score) in scores.enumerated() {
            recordFilter.severityScores = [score]
            assert(recordFilter.isActive)
            try checkFilter(scoredEntries, [scoredEntries[index]])
        }
        recordFilter.severityScores = [4, 10]
        try checkFilter(scoredEntries, [scoredEntries[4], scoredEntries[10]])
        recordFilter.severityScores = [0, nil]
        try checkFilter(scoredEntries, [scoredEntries[0], scoredEntries[11]])
        var overlap = HeadacheEntry()
        try overlap.setInterval(start: date(2026, 1, 2, 23), end: date(2026, 1, 3, 1))
        overlap.severity = 3
        var endsAtMidnight = overlap
        endsAtMidnight.id = UUID()
        try endsAtMidnight.setInterval(start: date(2026, 1, 2, 23), end: date(2026, 1, 3))
        var startsAfter = overlap
        startsAfter.id = UUID()
        try startsAfter.setInterval(start: date(2026, 1, 4), end: date(2026, 1, 4, 1))
        let filterEntries = [overlap, endsAtMidnight, startsAfter] + scoredEntries
        recordFilter.startDate = date(2026, 1, 3)
        recordFilter.endDate = date(2026, 1, 3, 12)
        recordFilter.severityScores = [3]
        try checkFilter(filterEntries, [overlap, scoredEntries[3]])
        recordFilter.startDate = date(2026, 1, 4)
        do {
            _ = try recordFilter.apply(to: filterEntries, calendar: calendar)
            fatalError("A reversed filter date range must surface an error")
        } catch DiaryReportError.invalidRange {}
        recordFilter = DiaryRecordFilter()
        try checkFilter(filterEntries, filterEntries)
        assert(!recordFilter.isActive)
        recordFilter.endDate = date(2026, 1, 2)
        assert(recordFilter.isActive)
        try checkFilter(filterEntries, [overlap, endsAtMidnight])
        recordFilter = DiaryRecordFilter()

        var dstCalendar = calendar
        dstCalendar.timeZone = TimeZone(identifier: "America/Los_Angeles")!
        let parser = ISO8601DateFormatter()
        var repeatedHour = HeadacheEntry()
        try repeatedHour.setInterval(
            start: parser.date(from: "2026-11-01T01:50:00-07:00")!,
            end: parser.date(from: "2026-11-01T01:10:00-08:00")!
        )
        let dstSegments = DiaryStatistics.daySegments(DiaryData(entries: [repeatedHour]), on: repeatedHour.startedAt, now: repeatedHour.effectiveEndAt, calendar: dstCalendar)
        assert(dstSegments.count == 1 && dstSegments[0].arcs.count == 2)
        assert(dstSegments[0].arcs.allSatisfy { $0.startFraction <= $0.endFraction })
        assert(abs(dstSegments[0].arcs[0].endFraction - 2.0 / 24) < 0.000001)
        assert(abs(dstSegments[0].arcs[1].startFraction - 1.0 / 24) < 0.000001)

        try Data("invalid json".utf8).write(to: file)
        do {
            _ = try DiaryFile.load(from: file)
            fatalError("Corrupt data must not be treated as an empty diary")
        } catch {
            let originalData = try Data(contentsOf: file)
            assert(originalData == Data("invalid json".utf8))
        }
        print("Diary model tests passed")
    }
}
