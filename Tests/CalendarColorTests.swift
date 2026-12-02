import AppKit
import SwiftUI
@testable import HeadacheDiary

@main
struct CalendarColorTests {
    @MainActor
    static func main() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let day = calendar.date(from: DateComponents(year: 2026, month: 1, day: 1))!
        let start = day.addingTimeInterval(6 * 3600)
        let end = day.addingTimeInterval(12 * 3600)
        for score: Int? in [0, 1, 3, 4, 6, 7, 10, nil] {
            var entry = HeadacheEntry()
            entry.startedAt = start
            entry.endedAt = end
            entry.severity = score
            let segments = DiaryStatistics.daySegments(DiaryData(entries: [entry]), on: day, now: end, calendar: calendar)
            let expected = score.map { PainSeverityBand($0).color } ?? .gray
            assert(renderedArc(segments, contains: expected), "Arc must match severity \(String(describing: score))")
        }
        let ongoing = DiaryStatistics.daySegments(DiaryData(activeStartedAt: start), on: day, now: end, calendar: calendar)
        assert(renderedArc(ongoing, contains: .gray), "An unscored ongoing episode must not imply moderate pain")
        print("Calendar arc color rendering tests passed")
    }

    @MainActor
    private static func renderedArc(_ segments: [DiaryStatistics.DaySegment], contains expected: Color) -> Bool {
        let renderer = ImageRenderer(content:
            EpisodeClock(segments: segments)
                .frame(width: 45, height: 52)
                .background(.white)
                .environment(\.colorScheme, .light)
        )
        renderer.scale = 3
        let swatch = ImageRenderer(content: expected.frame(width: 4, height: 4).environment(\.colorScheme, .light))
        guard let tiff = renderer.nsImage?.tiffRepresentation,
              let bitmap = NSBitmapImageRep(data: tiff),
              let swatchData = swatch.nsImage?.tiffRepresentation,
              let swatchBitmap = NSBitmapImageRep(data: swatchData),
              let target = swatchBitmap.colorAt(x: 1, y: 1)?.usingColorSpace(.sRGB) else {
            fatalError("Unable to render calendar arc")
        }
        for x in 0..<bitmap.pixelsWide {
            for y in 0..<bitmap.pixelsHigh {
                guard let pixel = bitmap.colorAt(x: x, y: y)?.usingColorSpace(.sRGB) else {
                    fatalError("Unable to read rendered pixel")
                }
                if abs(pixel.redComponent - target.redComponent) < 0.04
                    && abs(pixel.greenComponent - target.greenComponent) < 0.04
                    && abs(pixel.blueComponent - target.blueComponent) < 0.04 {
                    return true
                }
            }
        }
        return false
    }
}
