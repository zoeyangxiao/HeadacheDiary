import Foundation

enum PainArea: String, Codable, CaseIterable {
    case foreheadLeft, foreheadCenter, foreheadRight
    case templeLeft, templeRight, eyeLeft, eyeRight, jawLeft, jawRight
    case crown, backUpperLeft, backUpperRight, occipitalLeft, occipitalCenter, occipitalRight
    case neckLeft, neckRight

    var title: String {
        switch self {
        case .foreheadLeft: return "左额"
        case .foreheadCenter: return "额头中央"
        case .foreheadRight: return "右额"
        case .templeLeft: return "左太阳穴"
        case .templeRight: return "右太阳穴"
        case .eyeLeft: return "左眼周"
        case .eyeRight: return "右眼周"
        case .jawLeft: return "左下颌"
        case .jawRight: return "右下颌"
        case .crown: return "头顶"
        case .backUpperLeft: return "左后头部上方"
        case .backUpperRight: return "右后头部上方"
        case .occipitalLeft: return "左后脑勺"
        case .occipitalCenter: return "后脑勺中央"
        case .occipitalRight: return "右后脑勺"
        case .neckLeft: return "左后颈"
        case .neckRight: return "右后颈"
        }
    }
}

enum PainSeverityBand: CaseIterable, Hashable {
    case none, mild, moderate, severe, extreme, unrecorded

    init(_ score: Int?) {
        guard let score = score else {
            self = .unrecorded
            return
        }
        switch score {
        case 0: self = .none
        case 1...3: self = .mild
        case 4...6: self = .moderate
        case 7...9: self = .severe
        default: self = .extreme
        }
    }

    var title: String {
        switch self {
        case .none: return "无痛"
        case .mild: return "轻微"
        case .moderate: return "中至重度"
        case .severe: return "重度"
        case .extreme: return "无法忍受"
        case .unrecorded: return "未填写"
        }
    }
}

struct DiaryRecordFilter {
    var startDate: Date?
    var endDate: Date?
    var severityScores: Set<Int?> = []

    var isActive: Bool { startDate != nil || endDate != nil || !severityScores.isEmpty }

    func apply(to entries: [HeadacheEntry], calendar: Calendar = .current) throws -> [HeadacheEntry] {
        let end = endDate ?? Date()
        let start = startDate ?? entries.map(\.startedAt).min() ?? end
        let interval = try DiaryStatistics.dateRange(from: start, through: end, calendar: calendar)
        return entries.filter { entry in
            let matchesDate = DiaryStatistics.overlaps(
                start: entry.startedAt, end: entry.effectiveEndAt, interval: interval
            )
            let matchesSeverity = severityScores.isEmpty || severityScores.contains(entry.severity)
            return matchesDate && matchesSeverity
        }
    }
}

struct HeadacheEntry: Codable, Identifiable, Equatable {
    var id = UUID()
    var startedAt = Date()
    var durationMinutes = 0
    var severity: Int? = 5
    var location = ""
    var symptoms = ""
    var triggers = ""
    var medication = ""
    var relief = ""
    var notes = ""
    var durationSeconds: Int?
    var needsDetails: Bool?
    var painAreas: [PainArea]?
    var endedAt: Date?
    var selectedSymptoms: [String]?
    var selectedTriggers: [String]?
    var selectedMedications: [String]?
    var selectedReliefMethods: [String]?

    var effectiveEndAt: Date {
        endedAt ?? startedAt.addingTimeInterval(TimeInterval(durationSeconds ?? durationMinutes * 60))
    }

    var elapsedSeconds: Int {
        Int(effectiveEndAt.timeIntervalSince(startedAt))
    }

    mutating func setInterval(start: Date, end: Date) throws {
        guard end >= start else { throw DiaryTimerError.endBeforeStart }
        startedAt = start
        endedAt = end
        let seconds = Int(end.timeIntervalSince(start))
        durationSeconds = seconds
        durationMinutes = seconds / 60
    }

    mutating func togglePainArea(_ area: PainArea) {
        var selected = painAreas ?? []
        if selected.contains(area) {
            selected.removeAll { $0 == area }
        } else {
            selected.append(area)
        }
        painAreas = selected
    }
}

enum DiaryTimerError: LocalizedError {
    case alreadyStarted
    case notStarted
    case clockMovedBackwards
    case endBeforeStart

    var errorDescription: String? {
        switch self {
        case .alreadyStarted: return "已有一次头痛正在计时。"
        case .notStarted: return "当前没有正在计时的头痛。"
        case .clockMovedBackwards: return "设备时间早于开始时间，请检查设备日期和时间后重试。"
        case .endBeforeStart: return "结束时间不能早于开始时间。"
        }
    }
}

struct DiaryData: Codable, Equatable {
    var entries: [HeadacheEntry] = []
    var activeStartedAt: Date?

    mutating func start(at now: Date) throws {
        guard activeStartedAt == nil else { throw DiaryTimerError.alreadyStarted }
        activeStartedAt = now
    }

    mutating func finish(at now: Date) throws {
        guard let start = activeStartedAt else { throw DiaryTimerError.notStarted }
        guard now >= start else { throw DiaryTimerError.clockMovedBackwards }
        var entry = HeadacheEntry()
        try entry.setInterval(start: start, end: now)
        entry.severity = nil
        entry.needsDetails = true
        entries.append(entry)
        activeStartedAt = nil
    }
}

enum DiaryFile {
    static func load(from url: URL) throws -> DiaryData {
        do {
            let data = try Data(contentsOf: url)
            let decoder = JSONDecoder()
            do {
                return try decoder.decode(DiaryData.self, from: data)
            } catch DecodingError.typeMismatch {
                return DiaryData(entries: try decoder.decode([HeadacheEntry].self, from: data))
            }
        } catch let error as CocoaError where error.code == .fileReadNoSuchFile {
            return DiaryData()
        }
    }

    static func save(_ diary: DiaryData, to url: URL) throws {
        let directory = url.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(diary).write(to: url, options: .atomic)
    }
}

enum DiaryStatistics {
    enum Episode: Identifiable {
        case recorded(HeadacheEntry)
        case ongoing(startedAt: Date)

        var id: String {
            switch self {
            case .recorded(let entry): return entry.id.uuidString
            case .ongoing: return "ongoing"
            }
        }

        var startedAt: Date {
            switch self {
            case .recorded(let entry): return entry.startedAt
            case .ongoing(let start): return start
            }
        }

        func end(at now: Date) -> Date {
            switch self {
            case .recorded(let entry): return entry.effectiveEndAt
            case .ongoing: return now
            }
        }
    }

    struct DaySegment: Identifiable {
        let episode: Episode
        let start: Date
        let end: Date
        let arcs: [ClockArc]
        var id: String { episode.id }
    }

    struct ClockArc {
        let startFraction: Double
        let endFraction: Double
    }

    struct MonthlyCount: Identifiable {
        let month: Date
        let count: Int
        var id: Date { month }
    }

    static func startDates(_ diary: DiaryData) -> [Date] {
        diary.entries.map(\.startedAt) + (diary.activeStartedAt.map { [$0] } ?? [])
    }

    static func monthlyCounts(_ diary: DiaryData, now: Date = Date(), calendar: Calendar = .current) -> [MonthlyCount] {
        guard let currentMonth = calendar.dateInterval(of: .month, for: now)?.start else { return [] }
        let starts = startDates(diary)
        return (0..<12).reversed().compactMap { offset in
            guard let month = calendar.date(byAdding: .month, value: -offset, to: currentMonth),
                  let interval = calendar.dateInterval(of: .month, for: month) else { return nil }
            return MonthlyCount(month: month, count: starts.filter { $0 >= interval.start && $0 < interval.end }.count)
        }
    }

    static func entriesInLast30Days(_ entries: [HeadacheEntry], now: Date = Date(), calendar: Calendar = .current) -> [HeadacheEntry] {
        guard let start = calendar.date(byAdding: .day, value: -30, to: now) else { return [] }
        return entries.filter { $0.startedAt >= start && $0.startedAt <= now }
    }

    static func averageSeverity(_ entries: [HeadacheEntry]) -> Double? {
        let severities = entries.compactMap(\.severity)
        guard !severities.isEmpty else { return nil }
        return Double(severities.reduce(0, +)) / Double(severities.count)
    }

    static func episodes(_ diary: DiaryData, overlapping interval: DateInterval, now: Date) -> [Episode] {
        let episodes = diary.entries.map(Episode.recorded)
            + (diary.activeStartedAt.map { [Episode.ongoing(startedAt: $0)] } ?? [])
        return episodes.filter { episode in
            let start = episode.startedAt
            let end = episode.end(at: now)
            return overlaps(start: start, end: end, interval: interval)
        }
        .sorted {
            $0.startedAt == $1.startedAt ? $0.id < $1.id : $0.startedAt < $1.startedAt
        }
    }

    static func overlaps(start: Date, end: Date, interval: DateInterval) -> Bool {
        start < interval.end && (end > interval.start || (end == start && start >= interval.start))
    }

    static func daySegments(_ diary: DiaryData, on date: Date, now: Date, calendar: Calendar = .current) -> [DaySegment] {
        let start = calendar.startOfDay(for: date)
        guard let end = calendar.date(byAdding: .day, value: 1, to: start) else { return [] }
        let day = DateInterval(start: start, end: end)
        return episodes(diary, overlapping: day, now: now).map { episode in
            let clippedStart = max(start, episode.startedAt)
            let clippedEnd = min(end, episode.end(at: now))
            return DaySegment(
                episode: episode, start: clippedStart, end: clippedEnd,
                arcs: clockArcs(from: clippedStart, to: clippedEnd, day: day, calendar: calendar)
            )
        }
    }

    private static func clockArcs(from start: Date, to end: Date, day: DateInterval, calendar: Calendar) -> [ClockArc] {
        func fraction(_ date: Date) -> Double {
            if date == day.end { return 1 }
            let parts = calendar.dateComponents([.hour, .minute, .second], from: date)
            let seconds = (parts.hour ?? 0) * 3600 + (parts.minute ?? 0) * 60 + (parts.second ?? 0)
            return Double(seconds) / 86400
        }
        if let transition = calendar.timeZone.nextDaylightSavingTimeTransition(after: start),
           transition > start && transition <= end {
            // A repeated or skipped local hour must not stretch the arc into the rest of the day.
            let before = fraction(transition.addingTimeInterval(-1)) + 1 / 86400.0
            let first = ClockArc(startFraction: fraction(start), endFraction: before)
            return transition == end ? [first] : [
                first, ClockArc(startFraction: fraction(transition), endFraction: fraction(end))
            ]
        }
        return [ClockArc(startFraction: fraction(start), endFraction: fraction(end))]
    }

    static func dateRange(from start: Date, through end: Date, calendar: Calendar = .current) throws -> DateInterval {
        let first = calendar.startOfDay(for: start)
        let last = calendar.startOfDay(for: end)
        guard first <= last else { throw DiaryReportError.invalidRange }
        guard let exclusiveEnd = calendar.date(byAdding: .day, value: 1, to: last) else {
            throw DiaryReportError.invalidRange
        }
        return DateInterval(start: first, end: exclusiveEnd)
    }
}

enum DiaryReportError: LocalizedError {
    case invalidRange
    case cannotCreatePDF
    case cannotLayoutPDF

    var errorDescription: String? {
        switch self {
        case .invalidRange: return "结束日期不能早于开始日期，请重新选择。"
        case .cannotCreatePDF: return "无法创建 PDF，请稍后重试。"
        case .cannotLayoutPDF: return "无法完成 PDF 排版，请检查记录内容后重试。"
        }
    }
}
