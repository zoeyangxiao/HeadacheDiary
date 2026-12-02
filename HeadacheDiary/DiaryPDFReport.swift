import Foundation
import CoreGraphics
import CoreText

enum DiaryPDFReport {
    static func make(
        diary: DiaryData, from start: Date, through end: Date,
        now: Date = Date(), calendar: Calendar = .current
    ) throws -> Data {
        let interval = try DiaryStatistics.dateRange(from: start, through: end, calendar: calendar)
        let episodes = DiaryStatistics.episodes(diary, overlapping: interval, now: now)
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "zh_CN")
        formatter.calendar = calendar
        formatter.timeZone = calendar.timeZone
        formatter.dateFormat = "yyyy-MM-dd HH:mm:ss"
        let dayFormatter = DateFormatter()
        dayFormatter.locale = formatter.locale
        dayFormatter.calendar = calendar
        dayFormatter.timeZone = calendar.timeZone
        dayFormatter.dateFormat = "yyyy-MM-dd"

        var paragraphs = [
            "日期范围：\(dayFormatter.string(from: start)) 至 \(dayFormatter.string(from: end))（含首尾日期）",
            "导出时间：\(formatter.string(from: now))",
            "时区：\(calendar.timeZone.identifier)",
            "范围内涉及的发作：\(episodes.count) 次",
            "按发作时段与所选日期重叠筛选，跨天发作仅列一次。以下起止时间与持续时间均为完整发作记录；进行中的发作统计至导出时间。",
            "本报告为用户自行记录，可能不完整或存在误差，仅供医生问诊参考，不构成诊断或用药建议。"
        ]
        if episodes.isEmpty {
            paragraphs.append("所选日期范围没有发作记录。")
        }
        for (index, episode) in episodes.enumerated() {
            paragraphs.append("\n记录 \(index + 1)")
            paragraphs.append("开始：\(formatter.string(from: episode.startedAt))")
            switch episode {
            case .recorded(let entry):
                paragraphs.append("结束：\(formatter.string(from: entry.effectiveEndAt))")
                paragraphs.append("持续：\(duration(entry.elapsedSeconds))")
                paragraphs.append("疼痛程度：\(entry.severity.map { "\($0) / 10" } ?? "未填写")")
                paragraphs.append("疼痛部位：\(combined((entry.painAreas ?? []).map(\.title), entry.location))")
                paragraphs.append("伴随症状：\(combined(entry.selectedSymptoms ?? [], entry.symptoms))")
                paragraphs.append("可能的诱因：\(combined(entry.selectedTriggers ?? [], entry.triggers))")
                paragraphs.append("用药及剂量、时间：\(combined(entry.selectedMedications ?? [], entry.medication))")
                paragraphs.append("缓解方式及效果：\(combined(entry.selectedReliefMethods ?? [], entry.relief))")
                paragraphs.append("备注：\(combined([], entry.notes))")
                if entry.needsDetails == true { paragraphs.append("状态：待补充细节") }
            case .ongoing:
                paragraphs.append("结束：尚未结束（正在计时）")
                paragraphs.append("已持续：\(duration(Int(now.timeIntervalSince(episode.startedAt))))")
                paragraphs.append("状态：正在进行，尚未补充细节")
            }
        }
        return try render(paragraphs.joined(separator: "\n"))
    }

    private static func combined(_ selected: [String], _ other: String) -> String {
        let parts = selected + (other.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? [] : [other])
        return parts.isEmpty ? "未填写" : parts.joined(separator: "；")
    }

    private static func duration(_ seconds: Int) -> String {
        "\(seconds / 3600) 小时 \((seconds / 60) % 60) 分钟 \(seconds % 60) 秒"
    }

    private static func attributes(size: CGFloat) -> [NSAttributedString.Key: Any] {
        [
            NSAttributedString.Key(kCTFontAttributeName as String): CTFontCreateWithName("PingFangSC-Regular" as CFString, size, nil),
            NSAttributedString.Key(kCTForegroundColorAttributeName as String): CGColor(gray: 0.12, alpha: 1)
        ]
    }

    private static func render(_ text: String) throws -> Data {
        let data = NSMutableData()
        var page = CGRect(x: 0, y: 0, width: 595, height: 842)
        guard let consumer = CGDataConsumer(data: data),
              let context = CGContext(consumer: consumer, mediaBox: &page, [
                kCGPDFContextTitle as String: "头痛日记",
                kCGPDFContextCreator as String: "头痛日记 App"
              ] as CFDictionary) else { throw DiaryReportError.cannotCreatePDF }

        var bodyAttributes = attributes(size: 12)
        var lineSpacing: CGFloat = 5
        let paragraphStyle = withUnsafePointer(to: &lineSpacing) { pointer in
            var setting = CTParagraphStyleSetting(
                spec: .lineSpacingAdjustment, valueSize: MemoryLayout<CGFloat>.size, value: pointer
            )
            return CTParagraphStyleCreate(&setting, 1)
        }
        bodyAttributes[NSAttributedString.Key(kCTParagraphStyleAttributeName as String)] = paragraphStyle
        let body = NSAttributedString(string: text, attributes: bodyAttributes)
        let framesetter = CTFramesetterCreateWithAttributedString(body)
        let path = CGPath(rect: CGRect(x: 42, y: 54, width: 511, height: 716), transform: nil)
        var offset = 0
        var pageNumber = 0
        while offset < body.length {
            let frame = CTFramesetterCreateFrame(framesetter, CFRange(location: offset, length: 0), path, nil)
            let visible = CTFrameGetVisibleStringRange(frame)
            guard visible.length > 0 else {
                context.closePDF()
                throw DiaryReportError.cannotLayoutPDF
            }
            context.beginPDFPage(nil)
            pageNumber += 1
            drawLine("头痛日记 · 就诊参考", size: 18, at: CGPoint(x: 42, y: 797), in: context)
            CTFrameDraw(frame, context)
            drawLine("第 \(pageNumber) 页 · 记录来源：用户自述", size: 10, at: CGPoint(x: 42, y: 28), in: context)
            context.endPDFPage()
            offset += visible.length
        }
        context.closePDF()
        return data as Data
    }

    private static func drawLine(_ text: String, size: CGFloat, at point: CGPoint, in context: CGContext) {
        context.textPosition = point
        let line = CTLineCreateWithAttributedString(NSAttributedString(string: text, attributes: attributes(size: size)))
        CTLineDraw(line, context)
    }
}
