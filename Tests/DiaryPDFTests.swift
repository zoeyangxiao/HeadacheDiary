import Foundation
import PDFKit

@main
struct DiaryPDFTests {
    static func main() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        func date(_ day: Int, _ hour: Int = 0) -> Date {
            calendar.date(from: DateComponents(year: 2026, month: 1, day: day, hour: hour))!
        }
        var entry = HeadacheEntry()
        try entry.setInterval(start: date(2, 23), end: date(3, 2))
        entry.severity = 7
        entry.painAreas = [.templeLeft, .occipitalRight]
        entry.location = "补充部位"
        entry.selectedSymptoms = ["畏光", "恶心"]
        entry.symptoms = "补充症状"
        entry.selectedTriggers = ["睡眠不足"]
        entry.triggers = "补充诱因"
        entry.selectedMedications = ["瑞美吉泮"]
        entry.medication = "按实际情况记录的剂量和时间"
        entry.selectedReliefMethods = ["冷敷"]
        entry.relief = "略有缓解"
        entry.notes = String(repeating: "这是一段需要跨页保留的日记备注。\n", count: 300) + "长备注结束标记"
        entry.needsDetails = true
        var excluded = HeadacheEntry()
        try excluded.setInterval(start: date(4), end: date(4, 1))
        excluded.notes = "不应导出的范围外内容"
        let diary = DiaryData(entries: [excluded, entry], activeStartedAt: date(3, 20))
        let data = try DiaryPDFReport.make(diary: diary, from: date(3), through: date(3), now: date(3, 21), calendar: calendar)
        guard let pdf = PDFDocument(data: data), let raw = pdf.string else {
            fatalError("Export must be a readable PDF")
        }
        let text = raw.components(separatedBy: .whitespacesAndNewlines).joined()
        assert(pdf.pageCount > 1)
        for expected in ["2026-01-0223:00:00", "2026-01-0302:00:00", "3小时0分钟0秒",
                         "7/10", "左太阳穴", "右后脑勺", "补充部位", "畏光", "恶心", "补充症状",
                         "睡眠不足", "补充诱因", "瑞美吉泮", "按实际情况记录的剂量和时间",
                         "冷敷", "略有缓解", "待补充细节", "长备注结束标记", "尚未结束",
                         "1小时0分钟0秒", "范围内涉及的发作：2次"] {
            assert(text.contains(expected), "Missing PDF content: \(expected)")
        }
        assert(!text.contains("不应导出的范围外内容"))
        assert(text.components(separatedBy: "记录1").count == 2)
        for index in 0..<pdf.pageCount {
            let pageText = pdf.page(at: index)!.string!
            assert(pageText.contains("就诊参考") && pageText.contains("第 \(index + 1) 页"))
            assert(pdf.page(at: index)!.bounds(for: .mediaBox).height == 842)
        }
        let emptyData = try DiaryPDFReport.make(diary: DiaryData(), from: date(1), through: date(1), calendar: calendar)
        let emptyText = PDFDocument(data: emptyData)!.string!
        assert(emptyText.contains("没有发作记录"))
        do {
            _ = try DiaryPDFReport.make(diary: diary, from: date(4), through: date(3), calendar: calendar)
            fatalError("Reversed PDF range must fail")
        } catch DiaryReportError.invalidRange {}
        print("PDF export tests passed (\(pdf.pageCount) pages, all fields and final note preserved)")
    }
}
