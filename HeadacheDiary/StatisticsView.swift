import SwiftUI
import Charts

struct StatisticsView: View {
    let diary: DiaryData
    let onSelectEntry: (HeadacheEntry) -> Void
    let onSelectActive: () -> Void
    @State private var displayedMonth = Date()
    @State private var selectedDay: Date?
    @State private var showingExport = false
    private let calendar = Calendar.current
    private let columns = Array(repeating: GridItem(.flexible(), spacing: 0), count: 7)

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                calendarSection
                chartSection
                recentSection
                Button {
                    showingExport = true
                } label: {
                    Label("导出日记 PDF", systemImage: "square.and.arrow.up")
                        .frame(maxWidth: .infinity, minHeight: 44)
                }
                .buttonStyle(SketchButtonStyle(fill: SketchPalette.mint))
                .accessibilityIdentifier("export-diary")
                GroupBox("全部记录") {
                    LabeledContent("记录总数", value: "\(diary.entries.count)")
                }
                .sheet(isPresented: $showingExport) {
                    DiaryExportView(diary: diary)
                }
                GroupBox("关于数据") {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("记录仅保存在这台设备上，不会自动同步。删除应用可能导致数据丢失。")
                        Text("本应用仅用于记录，不提供医疗诊断或治疗建议。")
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                }
            }
            .padding()
        }
        .sketchScreen()
    }

    private var calendarSection: some View {
        GroupBox {
            TimelineView(.periodic(from: .now, by: 60)) { context in
                VStack(alignment: .leading, spacing: 12) {
                    calendarView(now: context.date)
                    Text("0 时在上 · 顺时针 24 小时 · 每圈一次发作")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                    if let day = selectedDay {
                        dayRecords(day, now: context.date)
                    }
                }
            }
        }
    }

    private var chartSection: some View {
        let monthly = DiaryStatistics.monthlyCounts(diary, calendar: calendar)
        let maximum = max(1, monthly.map(\.count).max() ?? 0)
        let labels = monthly.enumerated().filter { $0.offset.isMultiple(of: 2) || $0.offset == 11 }.map { $0.element.month }
        let ticks = Array(stride(from: 0, through: maximum, by: max(1, (maximum + 3) / 4)))
        return GroupBox("最近 12 个月发作次数") {
            VStack(alignment: .leading, spacing: 12) {
                Chart(monthly) { item in
                    LineMark(x: .value("月份", item.month, unit: .month), y: .value("次数", item.count))
                        .foregroundStyle(SketchPalette.ink)
                        .lineStyle(StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
                    PointMark(x: .value("月份", item.month, unit: .month), y: .value("次数", item.count))
                        .foregroundStyle(SketchPalette.ink)
                        .symbolSize(34)
                }
                .chartYScale(domain: 0...maximum)
                .chartXAxis {
                    AxisMarks(values: labels) { _ in
                        AxisValueLabel(format: .dateTime.month(.abbreviated))
                    }
                }
                .chartYAxis {
                    AxisMarks(position: .leading, values: ticks) {
                        AxisGridLine()
                        AxisValueLabel()
                    }
                }
                .frame(height: 200)
                .accessibilityLabel("最近 12 个月发作次数折线图")
                Text("按开始时间计数，包括正在进行的发作。")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var recentSection: some View {
        let recent = DiaryStatistics.entriesInLast30Days(diary.entries, calendar: calendar)
        let now = Date()
        let recentActive: Bool
        if let start = diary.activeStartedAt,
           let cutoff = calendar.date(byAdding: .day, value: -30, to: now) {
            recentActive = start >= cutoff && start <= now
        } else {
            recentActive = false
        }
        return GroupBox("最近 30 天") {
            VStack(alignment: .leading, spacing: 8) {
                LabeledContent("发作次数", value: "\(recent.count + (recentActive ? 1 : 0))")
                if let average = DiaryStatistics.averageSeverity(recent) {
                    LabeledContent("平均疼痛程度", value: String(format: "%.1f / 10", average))
                } else {
                    Text("暂无疼痛程度记录").foregroundStyle(.secondary)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func calendarView(now: Date) -> some View {
        VStack(spacing: 12) {
            HStack {
                Button {
                    changeMonth(by: -1)
                } label: {
                    Image(systemName: "chevron.left").frame(width: 44, height: 44)
                }
                .accessibilityLabel("上个月")
                Spacer()
                Text(displayedMonth, format: .dateTime.year().month(.wide)).font(.headline)
                Spacer()
                Button {
                    changeMonth(by: 1)
                } label: {
                    Image(systemName: "chevron.right").frame(width: 44, height: 44)
                }
                .accessibilityLabel("下个月")
            }
            LazyVGrid(columns: columns, spacing: 4) {
                ForEach(0..<7, id: \.self) { offset in
                    Text(calendar.shortStandaloneWeekdaySymbols[(calendar.firstWeekday - 1 + offset) % 7])
                        .font(.caption)
                        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity)
                }
                if let interval = calendar.dateInterval(of: .month, for: displayedMonth),
                   let days = calendar.range(of: .day, in: .month, for: interval.start) {
                    let weekday = calendar.component(.weekday, from: interval.start)
                    let leading = (weekday - calendar.firstWeekday + 7) % 7
                    ForEach(0..<leading, id: \.self) { _ in
                        Color.clear.frame(height: 44).accessibilityHidden(true)
                    }
                    ForEach(Array(days), id: \.self) { day in
                        if let date = calendar.date(byAdding: .day, value: day - 1, to: interval.start) {
                            calendarDay(date, day: day, now: now)
                        }
                    }
                }
            }
        }
        .buttonStyle(.plain)
    }

    private func calendarDay(_ date: Date, day: Int, now: Date) -> some View {
        let segments = DiaryStatistics.daySegments(diary, on: date, now: now, calendar: calendar)
        let selected = selectedDay.map { calendar.isDate(date, inSameDayAs: $0) } ?? false
        return Button {
            selectedDay = selected ? nil : date
        } label: {
            ZStack {
                EpisodeClock(segments: segments)
                Text("\(day)")
                    .font(.caption)
                    .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                    .frame(width: 23, height: 23)
                    .background(selected ? SketchPalette.mint : .clear, in: Circle())
                    .overlay {
                        if selected {
                            Circle().stroke(SketchPalette.ink.opacity(0.6), lineWidth: 0.8)
                        }
                    }
            }
            .frame(maxWidth: .infinity)
            .frame(height: 52)
            .contentShape(Rectangle())
        }
        .accessibilityLabel("\(date.formatted(date: .long, time: .omitted))，\(segments.count) 次发作")
        .accessibilityHint(selected ? "收起当天记录" : "展开当天记录")
        .accessibilityIdentifier("calendar-day-\(day)")
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func dayRecords(_ day: Date, now: Date) -> some View {
        let segments = DiaryStatistics.daySegments(diary, on: day, now: now, calendar: calendar)
        return VStack(alignment: .leading, spacing: 10) {
            Divider()
            Text(day, format: .dateTime.year().month().day())
                .font(.headline)
            if segments.isEmpty {
                Text("当天没有发作记录").font(.subheadline).foregroundStyle(.secondary)
            }
            ForEach(segments) { segment in
                Button {
                    switch segment.episode {
                    case .recorded(let entry): onSelectEntry(entry)
                    case .ongoing: onSelectActive()
                    }
                } label: {
                    HStack {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("开始：\(segment.episode.startedAt.formatted(date: .abbreviated, time: .shortened))")
                            switch segment.episode {
                            case .recorded(let entry):
                                Text("结束：\(entry.effectiveEndAt.formatted(date: .abbreviated, time: .shortened))")
                            case .ongoing:
                                Text("正在计时 · 点此返回首页")
                            }
                        }
                        Spacer()
                        Image(systemName: "chevron.right").accessibilityHidden(true)
                    }
                    .font(.subheadline)
                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                    .padding(10)
                    .sketchCard(fill: SketchPalette.mint.opacity(0.35))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("calendar-entry-\(segment.id)")
            }
        }
    }

    private func changeMonth(by offset: Int) {
        guard let month = calendar.dateInterval(of: .month, for: displayedMonth)?.start,
              let next = calendar.date(byAdding: .month, value: offset, to: month) else { return }
        displayedMonth = next
        selectedDay = nil
    }
}

struct EpisodeClock: View {
    let segments: [DiaryStatistics.DaySegment]

    var body: some View {
        Canvas { context, size in
            let outerRadius = max(0, min(size.width, size.height) / 2 - 2)
            let innerRadius = min(14, outerRadius)
            let spacing: CGFloat = segments.count > 1 ? min(3.5, (outerRadius - innerRadius) / CGFloat(segments.count - 1)) : 0
            let lineWidth: CGFloat = segments.count > 1 ? min(2, max(0.25, spacing * 0.65)) : 2
            let center = CGPoint(x: size.width / 2, y: size.height / 2)
            for (index, segment) in segments.enumerated() {
                let radius = innerRadius + CGFloat(index) * spacing
                let color: Color
                switch segment.episode {
                case .recorded(let entry):
                    color = entry.severity.map { PainSeverityBand($0).color } ?? .gray
                case .ongoing:
                    color = .gray
                }
                let bounds = CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2)
                context.stroke(Path(ellipseIn: bounds), with: .color(color.opacity(0.12)), lineWidth: lineWidth)
                for interval in segment.arcs {
                    var arc = Path()
                    arc.addArc(
                        center: center, radius: radius,
                        startAngle: .degrees(interval.startFraction * 360 - 90),
                        endAngle: .degrees(interval.endFraction * 360 - 90),
                        clockwise: false
                    )
                    context.stroke(arc, with: .color(color), style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                    let angle = interval.startFraction * 2 * .pi - .pi / 2
                    let marker = CGRect(
                        x: center.x + radius * CGFloat(cos(angle)) - lineWidth / 2,
                        y: center.y + radius * CGFloat(sin(angle)) - lineWidth / 2,
                        width: lineWidth, height: lineWidth
                    )
                    context.fill(Path(ellipseIn: marker), with: .color(color))
                }
            }
        }
        .accessibilityHidden(true)
    }
}
