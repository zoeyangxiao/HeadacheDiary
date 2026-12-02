import SwiftUI

@main
struct HeadacheDiaryApp: App {
    var body: some Scene {
        WindowGroup {
            DiaryRootView()
        }
    }
}

@MainActor
final class DiaryStore: ObservableObject {
    @Published private(set) var diary = DiaryData()
    @Published var errorMessage: String?
    @Published private(set) var isAvailable = false
    private let fileURL: URL

    init() {
        let directory = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        fileURL = directory.appendingPathComponent("HeadacheDiary/entries.json")
        do {
            diary = try DiaryFile.load(from: fileURL)
            isAvailable = true
        } catch {
            errorMessage = "无法读取日记，已暂停修改以保护现有数据。请勿删除应用，并联系技术支持。\n\(error.localizedDescription)"
        }
    }

    func save(_ entry: HeadacheEntry) -> Bool {
        var updated = diary
        if let index = updated.entries.firstIndex(where: { $0.id == entry.id }) {
            updated.entries[index] = entry
        } else {
            updated.entries.append(entry)
        }
        return persist(updated)
    }

    func delete(_ entry: HeadacheEntry) {
        var updated = diary
        updated.entries.removeAll { $0.id == entry.id }
        _ = persist(updated)
    }

    func startTimer() {
        updateTimer { try $0.start(at: Date()) }
    }

    func finishTimer() {
        updateTimer { try $0.finish(at: Date()) }
    }

    private func updateTimer(_ change: (inout DiaryData) throws -> Void) {
        var updated = diary
        do {
            try change(&updated)
            _ = persist(updated)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func persist(_ updated: DiaryData) -> Bool {
        guard isAvailable else {
            errorMessage = "日记数据不可用，无法保存更改。"
            return false
        }
        do {
            try DiaryFile.save(updated, to: fileURL)
            diary = updated
            return true
        } catch {
            errorMessage = "保存失败，原有记录未更改：\(error.localizedDescription)"
            return false
        }
    }
}

private enum EditorSheet: Identifiable {
    case new
    case edit(HeadacheEntry)

    var id: String {
        switch self {
        case .new: return "new"
        case .edit(let entry): return entry.id.uuidString
        }
    }

    var entry: HeadacheEntry {
        switch self {
        case .new: return HeadacheEntry()
        case .edit(let entry): return entry
        }
    }

    var title: String {
        switch self {
        case .new: return "新建记录"
        case .edit: return "编辑记录"
        }
    }
}

struct DiaryRootView: View {
    @StateObject private var store = DiaryStore()
    @State private var editor: EditorSheet?
    @State private var pendingDeletion: HeadacheEntry?
    @State private var selectedTab = 0
    @State private var recordFilter = DiaryRecordFilter()
    @State private var isRecordFilterExpanded = false

    private var sortedEntries: [HeadacheEntry] {
        store.diary.entries.sorted { $0.startedAt > $1.startedAt }
    }

    private var filteredEntries: Result<[HeadacheEntry], Error> {
        Result { try recordFilter.apply(to: sortedEntries) }
    }

    private var filterToolbarPlacement: ToolbarItemPlacement {
        #if canImport(UIKit)
        return .navigationBarLeading
        #else
        return .navigation
        #endif
    }

    var body: some View {
        TabView(selection: $selectedTab) {
            NavigationStack {
                TimerHomeView(store: store)
            }
            .tabItem { Label("首页", systemImage: "house") }
            .tag(0)

            NavigationStack {
                Group {
                    if !store.isAvailable {
                        Text("无法读取日记，已暂停修改以保护现有数据。")
                            .padding()
                    } else {
                        List {
                            if isRecordFilterExpanded {
                                Section {
                                    RecordFilterView(
                                        filter: $recordFilter,
                                        earliestRecordDate: sortedEntries.last?.startedAt ?? Date()
                                    )
                                    .sketchListRow(fill: SketchPalette.yellow.opacity(0.35))
                                }
                            }
                            switch filteredEntries {
                            case .success(let entries):
                                Section {
                                    if sortedEntries.isEmpty {
                                        VStack(spacing: 12) {
                                            Image("RecordEmptyHead")
                                                .resizable()
                                                .scaledToFit()
                                                .frame(width: 100, height: 100)
                                                .accessibilityHidden(true)
                                            Text("还没有头痛记录").font(.headline)
                                            Text("点击右上角的加号，记录一次发作。")
                                                .foregroundStyle(.secondary)
                                        }
                                        .frame(maxWidth: .infinity)
                                        .padding()
                                        .sketchListRow()
                                    } else if entries.isEmpty {
                                        Text("没有符合筛选条件的记录，可调整条件或重置筛选。")
                                            .foregroundStyle(.secondary)
                                            .sketchListRow()
                                    } else {
                                        ForEach(entries) { entry in
                                            Button {
                                                editor = .edit(entry)
                                            } label: {
                                                EntryRow(entry: entry)
                                            }
                                            .buttonStyle(.plain)
                                            .foregroundStyle(SketchPalette.ink, SketchPalette.secondaryInk)
                                            .accessibilityIdentifier("record-row-\(entry.id)")
                                            .swipeActions {
                                                Button("删除", role: .destructive) {
                                                    pendingDeletion = entry
                                                }
                                            }
                                            .sketchListRow()
                                        }
                                    }
                                } header: {
                                    Text("显示 \(entries.count) / \(sortedEntries.count) 条记录")
                                        .accessibilityIdentifier("record-result-count")
                                }
                            case .failure(let error):
                                Section {
                                    Text(error.localizedDescription)
                                        .foregroundStyle(.red)
                                        .accessibilityIdentifier("record-filter-error")
                                        .sketchListRow()
                                }
                            }
                        }
                        .listStyle(.plain)
                        .scrollContentBackground(.hidden)
                        .sketchScreen()
                    }
                }
                .toolbar {
                    ToolbarItem(placement: filterToolbarPlacement) {
                        Button {
                            isRecordFilterExpanded.toggle()
                        } label: {
                            Label("筛选", systemImage: "line.3.horizontal.decrease")
                                .labelStyle(.titleAndIcon)
                        }
                        .disabled(!store.isAvailable)
                        .accessibilityIdentifier("toggle-record-filters")
                        .accessibilityValue(isRecordFilterExpanded ? "已展开" : "已收起")
                        .accessibilityHint("展开或收起筛选条件，收起后仍保留已选条件")
                    }
                    ToolbarItem(placement: .primaryAction) {
                        Button {
                            editor = .new
                        } label: {
                            Label("新建记录", systemImage: "plus")
                        }
                        .disabled(!store.isAvailable)
                    }
                }
            }
            .tabItem { Label("记录", systemImage: "book.closed") }
            .tag(1)

            NavigationStack {
                Group {
                    if store.isAvailable {
                        StatisticsView(
                            diary: store.diary,
                            onSelectEntry: { editor = .edit($0) },
                            onSelectActive: { selectedTab = 0 }
                        )
                    } else {
                        Text("无法读取日记，暂无法显示统计。")
                    }
                }
            }
            .tabItem { Label("统计", systemImage: "chart.bar") }
            .tag(2)

            #if canImport(UIKit)
            NavigationStack {
                ThemeView()
            }
            .tabItem { Label("主题", systemImage: "paintpalette") }
            .tag(3)
            #endif
        }
        .tint(SketchPalette.ink)
        .sheet(item: $editor) { sheet in
            EntryEditor(entry: sheet.entry, title: sheet.title, store: store)
        }
        .alert("操作失败", isPresented: Binding(
            get: { editor == nil && store.errorMessage != nil },
            set: { if !$0 { store.errorMessage = nil } }
        )) {
            Button("知道了", role: .cancel) { store.errorMessage = nil }
        } message: {
            Text(store.errorMessage ?? "")
        }
        .confirmationDialog("删除这条记录？此操作无法撤销。", isPresented: Binding(
            get: { pendingDeletion != nil },
            set: { if !$0 { pendingDeletion = nil } }
        ), titleVisibility: .visible) {
            Button("删除记录", role: .destructive) {
                if let entry = pendingDeletion { store.delete(entry) }
                pendingDeletion = nil
            }
            Button("取消", role: .cancel) { pendingDeletion = nil }
        }
    }
}

struct RecordFilterView: View {
    @Binding var filter: DiaryRecordFilter
    let earliestRecordDate: Date
    private let severityOptions: [Int?] = (0...10).map { Optional.some($0) } + [nil]

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label("筛选记录", systemImage: "line.3.horizontal.decrease")
                    .font(.subheadline.weight(.semibold))
                Spacer(minLength: 12)
                Button {
                    filter = DiaryRecordFilter()
                } label: {
                    Text("重置")
                        .frame(minWidth: 44, minHeight: 44)
                        .contentShape(Rectangle())
                }
                    .font(.footnote.weight(.medium))
                    .buttonStyle(.borderless)
                    .disabled(!filter.isActive)
                    .accessibilityIdentifier("reset-record-filters")
                    .accessibilityHint("恢复默认日期范围和全部疼痛程度")
            }
            DatePicker("开始日期", selection: Binding(
                get: { filter.startDate ?? earliestRecordDate },
                set: { filter.startDate = $0 }
            ), in: ...Date(), displayedComponents: .date)
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
            .accessibilityIdentifier("filter-start-date")
            DatePicker("结束日期", selection: Binding(
                get: { filter.endDate ?? Date() },
                set: { filter.endDate = $0 }
            ), in: ...Date(), displayedComponents: .date)
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
            .accessibilityIdentifier("filter-end-date")
            Text("疼痛程度（可多选）")
                .accessibilityIdentifier("severity-filter-label")
            MultipleChoiceOptions(
                options: severityOptions.map { $0.map { String($0) } ?? "未填写" },
                selection: Binding(
                    get: { filter.severityScores.map { $0.map { String($0) } ?? "未填写" } },
                    set: { titles in
                        filter.severityScores = Set(severityOptions.filter { score in
                            titles?.contains(score.map { String($0) } ?? "未填写") == true
                        })
                    }
                ),
                columnCount: 4
            )
        }
    }
}

private struct TimerHomeView: View {
    @ObservedObject var store: DiaryStore

    var body: some View {
        GeometryReader { geometry in
            ScrollView {
                VStack(spacing: 24) {
                    if let startedAt = store.diary.activeStartedAt {
                        Text("正在记录这次头痛")
                            .font(.title2.bold())
                        TimelineView(.periodic(from: .now, by: 1)) { context in
                            let elapsed = max(0, Int(context.date.timeIntervalSince(startedAt)))
                            Text(String(format: "%02d:%02d:%02d", elapsed / 3600, (elapsed / 60) % 60, elapsed % 60))
                                .font(.system(size: 42, weight: .semibold, design: .rounded).monospacedDigit())
                                .accessibilityLabel("已计时 \(elapsed / 3600) 小时 \((elapsed / 60) % 60) 分钟 \(elapsed % 60) 秒")
                        }
                        Text("先好好休息，结束后再补充细节。")
                            .foregroundStyle(.secondary)
                        Button("结束计时") { store.finishTimer() }
                            .buttonStyle(SketchButtonStyle(fill: SketchPalette.lavender))
                    } else {
                        Text("头痛开始了吗？")
                            .font(.title2.bold())
                        Text("轻点开始，不用现在填写任何内容。")
                            .foregroundStyle(.secondary)
                        Button("开始计时") { store.startTimer() }
                            .buttonStyle(SketchButtonStyle(fill: SketchPalette.yellow))
                    }
                    if !store.isAvailable {
                        Text("日记数据无法读取，暂不能计时。")
                            .foregroundStyle(.secondary)
                    }
                    Text("结束后会自动保存，可在“记录”中补充细节。")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }
                .padding(24)
                .frame(maxWidth: 520)
                .frame(maxWidth: .infinity)
                .frame(minHeight: geometry.size.height)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .sketchScreen()
        .disabled(!store.isAvailable)
    }
}

private struct EntryRow: View {
    let entry: HeadacheEntry

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 6) {
                Text(entry.startedAt, format: .dateTime.year().month().day().hour().minute())
                    .font(.headline)
                Text("结束：\(entry.effectiveEndAt.formatted(date: .abbreviated, time: .shortened))")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                Text(durationText).font(.caption).foregroundStyle(.secondary)
                if entry.needsDetails == true {
                    Text("待补充")
                        .font(.caption)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .sketchCard(fill: SketchPalette.yellow)
                }
                if !locationSummary.isEmpty {
                    Text(locationSummary).font(.caption).foregroundStyle(.secondary)
                }
            }
            Spacer()
            if let severity = entry.severity {
                VStack {
                    Text("\(severity)").font(.title2.bold())
                    Text("疼痛 / 10").font(.caption)
                }
                .foregroundStyle(SketchPalette.ink)
                .padding(10)
                .sketchCard(fill: PainSeverityBand(severity).color.opacity(0.18))
            }
        }
        .padding(.vertical, 4)
    }

    private var durationText: String {
        let seconds = entry.elapsedSeconds
        return "持续 \(seconds / 3600) 小时 \((seconds / 60) % 60) 分钟 \(seconds % 60) 秒"
    }

    private var locationSummary: String {
        let areas = (entry.painAreas ?? []).map(\.title)
        return (areas + (entry.location.isEmpty ? [] : [entry.location])).joined(separator: "、")
    }
}

private struct EntryEditor: View {
    @Environment(\.dismiss) private var dismiss
    @State private var entry: HeadacheEntry
    @State private var end: Date
    @ObservedObject private var store: DiaryStore
    let title: String

    init(entry: HeadacheEntry, title: String, store: DiaryStore) {
        _entry = State(initialValue: entry)
        _end = State(initialValue: entry.effectiveEndAt)
        self.store = store
        self.title = title
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    GroupBox("发作") {
                        DatePicker("开始时间", selection: $entry.startedAt, in: ...Date())
                            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                        DatePicker("结束时间", selection: $end)
                            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                        if end < entry.startedAt {
                            Text("结束时间不能早于开始时间。")
                                .font(.footnote)
                                .foregroundStyle(.red)
                        } else if end > Date() {
                            Text("结束时间不能晚于当前时间。")
                                .font(.footnote)
                                .foregroundStyle(.red)
                        }
                    }
                    GroupBox("疼痛程度") {
                        Toggle(
                            "记录疼痛程度",
                            isOn: Binding(
                                get: { entry.severity != nil },
                                set: { entry.severity = $0 ? 5 : nil }
                            )
                        )
                        .accessibilityIdentifier("record-pain-severity")
                        if entry.severity != nil {
                            PainSeverityPicker(
                                value: Binding(
                                    get: { entry.severity ?? 5 },
                                    set: { entry.severity = $0 }
                                ))
                        }
                    }
                    GroupBox("疼痛部位") {
                        PainAreaPicker(entry: $entry)
                        TextField("其他部位或补充说明", text: $entry.location, axis: .vertical)
                    }
                    GroupBox("伴随症状（可多选）") {
                        MultipleChoiceField(
                            options: [
                                "恶心", "呕吐", "畏光", "畏声", "头晕", "疲乏",
                                "视物闪光", "视物模糊", "鼻塞或流泪", "颈肩不适",
                            ],
                            selection: $entry.selectedSymptoms,
                            otherText: $entry.symptoms,
                            placeholder: "其他症状或补充说明"
                        )
                    }
                    GroupBox("可能的诱因（可多选）") {
                        MultipleChoiceField(
                            options: [
                                "睡眠不足", "熬夜", "压力或紧张", "饮酒", "咖啡因变化", "漏餐或饥饿",
                                "饮水不足", "天气变化", "经期", "剧烈运动", "气味刺激", "强光或噪声",
                            ],
                            selection: $entry.selectedTriggers,
                            otherText: $entry.triggers,
                            placeholder: "其他可能的诱因或补充说明"
                        )
                    }
                    GroupBox("用药记录（可多选）") {
                        medicationGroup(
                            "常见止痛药",
                            options: ["布洛芬", "对乙酰氨基酚", "萘普生", "阿司匹林", "复方止痛药"]
                        )
                        medicationGroup(
                            "曲普坦类",
                            options: ["舒马曲普坦", "佐米曲普坦", "利扎曲普坦"]
                        )
                        medicationGroup(
                            "CGRP 阻断药",
                            options: ["瑞美吉泮", "乌布吉泮", "阿托吉泮", "加卡奈珠单抗", "依瑞奈尤单抗"]
                        )
                        TextField("其他药物、剂量及用药时间", text: $entry.medication, axis: .vertical)
                        Text("仅记录实际用药，不构成用药建议；请按医嘱或药品说明书使用。")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                    GroupBox("缓解方式（可多选）") {
                        MultipleChoiceField(
                            options: [
                                "安静休息", "睡眠", "暗室休息", "冷敷",
                                "热敷", "轻柔按摩", "放松呼吸", "补充水分",
                            ],
                            selection: $entry.selectedReliefMethods,
                            otherText: $entry.relief,
                            placeholder: "其他缓解方式及效果"
                        )
                    }
                    GroupBox("备注") {
                        TextField("其他想记录的内容", text: $entry.notes, axis: .vertical)
                    }
                }
                .padding()
            }
            .textFieldStyle(SketchTextFieldStyle())
            .sketchScreen()
            .navigationTitle(title)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") {
                        do {
                            try entry.setInterval(start: entry.startedAt, end: end)
                            entry.needsDetails = false
                            if store.save(entry) { dismiss() }
                        } catch {
                            store.errorMessage = error.localizedDescription
                        }
                    }
                    .disabled(end < entry.startedAt || end > Date())
                }
            }

        }
        .alert(
            "保存失败",
            isPresented: Binding(
                get: { store.errorMessage != nil },
                set: { if !$0 { store.errorMessage = nil } }
            )
        ) {
            Button("知道了", role: .cancel) { store.errorMessage = nil }
        } message: {
            Text(store.errorMessage ?? "")
        }
    }

    private func medicationGroup(_ title: String, options: [String]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.subheadline.weight(.semibold))
                .accessibilityAddTraits(.isHeader)
            MultipleChoiceOptions(options: options, selection: $entry.selectedMedications)
        }
    }
}

struct PainSeverityPicker: View {
    @Binding var value: Int

    var body: some View {
        let band = PainSeverityBand(value)
        VStack(spacing: 18) {
            Circle()
                .fill(band.color)
                .overlay { Circle().stroke(Color.black.opacity(0.78), lineWidth: 1.6) }
                .overlay {
                    PainFaceFeatures(band: band)
                        .stroke(Color.black.opacity(0.78), style: StrokeStyle(lineWidth: 2.4, lineCap: .round, lineJoin: .round))
                        .padding(2)
                }
                .frame(width: 76, height: 76)
                .accessibilityHidden(true)
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(band.title)
                    .font(.title3.bold())
                    .accessibilityIdentifier("pain-severity-title")
                Text("\(value) / 10")
                    .font(.subheadline.monospacedDigit())
                    .foregroundStyle(.secondary)
                    .accessibilityIdentifier("pain-severity-value")
            }
            HStack(alignment: .top, spacing: 3) {
                ForEach(1...10, id: \.self) { score in
                    Button {
                        value = score
                    } label: {
                        VStack(spacing: 8) {
                            SketchOutline()
                                .fill(score <= value ? PainSeverityBand(score).color : Color.secondary.opacity(0.18))
                                .overlay { SketchOutline().stroke(SketchPalette.ink.opacity(0.70), lineWidth: 0.8) }
                                .frame(height: 60)
                            Text("\(score)")
                                .font(.caption.monospacedDigit())
                                .fontWeight(score == value ? .bold : .regular)
                                .foregroundStyle(score == value ? .primary : .secondary)
                                .lineLimit(1)
                                .minimumScaleFactor(0.6)
                        }
                        .frame(maxWidth: .infinity)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("疼痛程度 \(score) 分")
                    .accessibilityValue(score == value ? "已选择" : "未选择")
                    .accessibilityAddTraits(score == value ? .isSelected : [])
                    .accessibilityIdentifier("pain-severity-\(score)")
                }
            }
            HStack(alignment: .top, spacing: 6) {
                Image(systemName: "info.circle").accessibilityHidden(true)
                Text(band.explanation)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .font(.footnote)
            .foregroundStyle(.secondary)
            Button {
                value = 0
            } label: {
                Text("0 · 无痛")
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .contentShape(Rectangle())
            }
            .font(.subheadline)
            .buttonStyle(.plain)
            .foregroundStyle(value == 0 ? .teal : .secondary)
            .accessibilityLabel("疼痛程度 0 分，无痛")
            .accessibilityValue(value == 0 ? "已选择" : "未选择")
            .accessibilityAddTraits(value == 0 ? .isSelected : [])
            .accessibilityIdentifier("pain-severity-0")
        }
        .padding(18)
        .frame(maxWidth: .infinity)
        .sketchCard(fill: SketchPalette.paper)
        .padding(.vertical, 8)
    }
}

extension PainSeverityBand {
    var color: Color {
        switch self {
        case .none: return .teal
        case .mild: return Color(red: 0.43, green: 0.73, blue: 0.12)
        case .moderate: return Color(red: 0.91, green: 0.49, blue: 0.13)
        case .severe, .extreme: return Color(red: 0.72, green: 0.13, blue: 0.18)
        case .unrecorded: return .gray
        }
    }

    var explanation: String {
        switch self {
        case .none: return "目前没有疼痛。"
        case .mild: return "仍能进行日常活动，疼痛尚可承受。"
        case .moderate: return "疼痛干扰专注、休息或日常活动。"
        case .severe: return "日常活动明显受限，需要休息或寻求帮助。"
        case .extreme: return "疼痛难以承受，请及时寻求医疗帮助。"
        case .unrecorded: return "尚未记录疼痛程度。"
        }
    }
}

private struct PainFaceFeatures: Shape {
    let band: PainSeverityBand

    func path(in rect: CGRect) -> Path {
        var path = Path()
        switch band {
        case .none, .mild, .moderate, .unrecorded:
            path.move(to: CGPoint(x: 28, y: 36))
            path.addQuadCurve(to: CGPoint(x: 40, y: 36), control: CGPoint(x: 34, y: 41))
            path.move(to: CGPoint(x: 60, y: 36))
            path.addQuadCurve(to: CGPoint(x: 72, y: 36), control: CGPoint(x: 66, y: 41))
        case .severe:
            path.move(to: CGPoint(x: 27, y: 40))
            path.addLine(to: CGPoint(x: 40, y: 35))
            path.move(to: CGPoint(x: 60, y: 35))
            path.addLine(to: CGPoint(x: 73, y: 40))
        case .extreme:
            for x: CGFloat in [29, 61] {
                path.move(to: CGPoint(x: x, y: 31))
                path.addLine(to: CGPoint(x: x + 10, y: 43))
                path.move(to: CGPoint(x: x + 10, y: 31))
                path.addLine(to: CGPoint(x: x, y: 43))
            }
        }
        switch band {
        case .none, .mild:
            path.move(to: CGPoint(x: 29, y: 57))
            path.addQuadCurve(to: CGPoint(x: 71, y: 57), control: CGPoint(x: 50, y: 64))
            path.addQuadCurve(to: CGPoint(x: 29, y: 57), control: CGPoint(x: 50, y: 79))
            path.closeSubpath()
        case .moderate, .unrecorded:
            path.move(to: CGPoint(x: 37, y: 65))
            path.addLine(to: CGPoint(x: 63, y: 65))
        case .severe:
            path.move(to: CGPoint(x: 33, y: 70))
            path.addQuadCurve(to: CGPoint(x: 67, y: 70), control: CGPoint(x: 50, y: 53))
        case .extreme:
            path.move(to: CGPoint(x: 24, y: 68))
            for index in 0..<7 {
                let x = 24 + CGFloat(index) * 7.5
                path.addQuadCurve(
                    to: CGPoint(x: x + 7.5, y: 68),
                    control: CGPoint(x: x + 3.75, y: index.isMultiple(of: 2) ? 61 : 75)
                )
            }
        }
        return path.applying(CGAffineTransform(scaleX: rect.width / 100, y: rect.height / 100))
    }
}

private struct MultipleChoiceField: View {
    let options: [String]
    @Binding var selection: [String]?
    @Binding var otherText: String
    let placeholder: String

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            MultipleChoiceOptions(options: options, selection: $selection)
            TextField(placeholder, text: $otherText, axis: .vertical)
        }
    }
}

private struct MultipleChoiceOptions: View {
    let options: [String]
    @Binding var selection: [String]?
    var columnCount = 2
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        if dynamicTypeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: 4) {
                ForEach(options, id: \.self) { option in
                    optionButton(option)
                }
            }
        } else {
            Grid(alignment: .leading, horizontalSpacing: columnCount > 2 ? 8 : 12, verticalSpacing: 4) {
                ForEach(Array(stride(from: 0, to: options.count, by: columnCount)), id: \.self) { index in
                    GridRow {
                        ForEach(0..<columnCount, id: \.self) { offset in
                            if index + offset < options.count {
                                optionButton(options[index + offset])
                            }
                        }
                    }
                }
            }
        }
    }

    private func optionButton(_ option: String) -> some View {
        let selected = selection?.contains(option) == true
        return Button {
            var updated = selection ?? []
            if selected {
                updated.removeAll { $0 == option }
            } else {
                updated.append(option)
            }
            selection = updated
        } label: {
            HStack(spacing: columnCount > 2 ? 6 : 8) {
                SketchCheckmark(isSelected: selected)
                Text(option)
                    .font(.subheadline)
                    .fixedSize(horizontal: false, vertical: true)
                    .foregroundStyle(.primary)
            }
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(option)
        .accessibilityValue(selected ? "已选择" : "未选择")
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

struct PainAreaPicker: View {
    @Binding var entry: HeadacheEntry
    @State private var side = HeadSide.front

    var body: some View {
        VStack(spacing: 16) {
            Text("轻点疼痛区域，可多选。左右以自己的身体为准。")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
            Picker("视角", selection: $side) {
                Text("正面").tag(HeadSide.front)
                Text("背面").tag(HeadSide.back)
            }
            .pickerStyle(.segmented)
            headDiagram
            if let areas = entry.painAreas, !areas.isEmpty {
                Text("已选：\(areas.map(\.title).joined(separator: "、"))")
                    .font(.footnote)
                    .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                Text("尚未选择部位")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(.vertical, 8)
    }

    private var headDiagram: some View {
        ZStack {
            if side == .front {
                HairShape()
                    .fill(Color(red: 0.27, green: 0.23, blue: 0.27))
                    .overlay { HairShape().stroke(Color.black.opacity(0.78), lineWidth: 1.4) }
                CrayonTexture(mask: .hair, color: Color(red: 0.75, green: 0.58, blue: 0.48))
            }
            HeadOutline.neck
                .fill(Color(red: 0.96, green: 0.78, blue: 0.65))
                .overlay { HeadOutline.neck.stroke(Color.black.opacity(0.78), lineWidth: 1.3) }
            CrayonTexture(mask: .neck, color: Color(red: 0.68, green: 0.37, blue: 0.31))
            ShirtShape(isBack: side == .back)
                .fill(Color(red: 0.71, green: 0.83, blue: 0.73))
                .overlay { ShirtShape(isBack: side == .back).stroke(Color.black.opacity(0.78), lineWidth: 1.4) }
            CollarShape(isBack: side == .back)
                .fill(Color(red: 0.93, green: 0.90, blue: 0.85))
                .overlay {
                    CollarShape(isBack: side == .back)
                        .stroke(Color.black.opacity(0.72), style: StrokeStyle(lineWidth: 1.2, lineJoin: .round))
                }
                .allowsHitTesting(false)
                .accessibilityHidden(true)
            HeadOutline.ears
                .fill(Color(red: 0.96, green: 0.78, blue: 0.65))
                .overlay { HeadOutline.ears.stroke(Color.black.opacity(0.78), lineWidth: 1.2) }
            (side == .front ? HeadOutline.head : HeadOutline.backHead)
                .fill(side == .front ? Color(red: 0.96, green: 0.78, blue: 0.65) : Color(red: 0.27, green: 0.23, blue: 0.27))
                .overlay {
                    (side == .front ? HeadOutline.head : HeadOutline.backHead)
                        .stroke(Color.black.opacity(0.78), lineWidth: 1.4)
                }
            CrayonTexture(mask: side == .front ? .head : .backHead, color: side == .front ? Color(red: 0.67, green: 0.39, blue: 0.32) : Color(red: 0.75, green: 0.58, blue: 0.48))
            if side == .front {
                HairFringe()
                    .fill(Color(red: 0.30, green: 0.22, blue: 0.25))
                HairDetails()
                    .stroke(Color(red: 0.70, green: 0.51, blue: 0.45).opacity(0.55), style: StrokeStyle(lineWidth: 1.1, lineCap: .round))
                FaceBlush()
                    .fill(Color(red: 0.76, green: 0.39, blue: 0.36).opacity(0.35))
            }
            ForEach(side.areas, id: \.self) { area in
                let region = HeadRegion(area: area, isBack: side == .back)
                let selected = entry.painAreas?.contains(area) == true
                Button {
                    entry.togglePainArea(area)
                } label: {
                    region
                        .fill(selected ? Color(red: 0.53, green: 0.38, blue: 0.80).opacity(0.48) : Color.white.opacity(0.001))
                        .overlay(region.stroke(side == .front ? Color(red: 0.45, green: 0.33, blue: 0.37).opacity(0.65) : Color.white.opacity(0.72), style: StrokeStyle(lineWidth: 0.8, dash: [2, 3])))
                        .contentShape(region)
                }
                .buttonStyle(.plain)
                .contentShape(region)
                .accessibilityLabel("\(side.title) \(area.title)")
                .accessibilityValue(selected ? "已选择" : "未选择")
            }
            if side == .front {
                FaceDetails()
                    .stroke(Color(red: 0.31, green: 0.23, blue: 0.31), style: StrokeStyle(lineWidth: 2, lineCap: .round))
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
        }
        .aspectRatio(300 / 390, contentMode: .fit)
        .frame(maxWidth: 300)
        .frame(maxWidth: .infinity)
    }
}

private enum TextureMask {
    case head, backHead, neck, hair

    func path(in rect: CGRect) -> Path {
        switch self {
        case .head: return HeadOutline.head.path(in: rect)
        case .backHead: return HeadOutline.backHead.path(in: rect)
        case .neck: return HeadOutline.neck.path(in: rect)
        case .hair: return HairShape().path(in: rect)
        }
    }
}

private struct CrayonTexture: View {
    let mask: TextureMask
    let color: Color

    var body: some View {
        Canvas { context, size in
            context.clip(to: mask.path(in: CGRect(origin: .zero, size: size)))
            var seed: UInt64 = 31721
            func random() -> CGFloat {
                seed = seed &* 6364136223846793005 &+ 1442695040888963407
                return CGFloat(seed >> 40) / CGFloat(1 << 24)
            }
            let scale = size.width / 300
            for index in 0..<3000 {
                let x = random() * size.width
                let y = random() * size.height
                if index.isMultiple(of: 3) {
                    let radius = (0.25 + random() * 0.7) * scale
                    context.fill(Path(ellipseIn: CGRect(x: x, y: y, width: radius, height: radius)), with: .color(color.opacity(0.12 + random() * 0.16)))
                } else {
                    var line = Path()
                    line.move(to: CGPoint(x: x, y: y))
                    line.addLine(to: CGPoint(x: x + (0.4 + random() * 2.8) * scale, y: y - (0.3 + random() * 1.5) * scale))
                    context.stroke(line, with: .color(color.opacity(0.08 + random() * 0.14)), lineWidth: max(0.3, scale * 0.5))
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

private struct HairShape: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: 44, y: 233))
        path.addCurve(to: CGPoint(x: 43, y: 112), control1: CGPoint(x: 22, y: 210), control2: CGPoint(x: 32, y: 152))
        path.addCurve(to: CGPoint(x: 150, y: 13), control1: CGPoint(x: 43, y: 39), control2: CGPoint(x: 87, y: 8))
        path.addCurve(to: CGPoint(x: 257, y: 112), control1: CGPoint(x: 213, y: 8), control2: CGPoint(x: 257, y: 39))
        path.addCurve(to: CGPoint(x: 256, y: 233), control1: CGPoint(x: 268, y: 152), control2: CGPoint(x: 278, y: 210))
        path.addCurve(to: CGPoint(x: 216, y: 263), control1: CGPoint(x: 258, y: 249), control2: CGPoint(x: 238, y: 261))
        path.addLine(to: CGPoint(x: 84, y: 263))
        path.addCurve(to: CGPoint(x: 44, y: 233), control1: CGPoint(x: 62, y: 261), control2: CGPoint(x: 42, y: 249))
        path.closeSubpath()
        return path.applying(CGAffineTransform(scaleX: rect.width / 300, y: rect.height / 390))
    }
}

private struct HairFringe: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: 55, y: 84))
        path.addCurve(to: CGPoint(x: 150, y: 25), control1: CGPoint(x: 70, y: 40), control2: CGPoint(x: 102, y: 24))
        path.addCurve(to: CGPoint(x: 245, y: 84), control1: CGPoint(x: 198, y: 24), control2: CGPoint(x: 230, y: 40))
        path.addCurve(to: CGPoint(x: 155, y: 48), control1: CGPoint(x: 210, y: 64), control2: CGPoint(x: 179, y: 61))
        path.addCurve(to: CGPoint(x: 55, y: 84), control1: CGPoint(x: 125, y: 70), control2: CGPoint(x: 90, y: 68))
        path.closeSubpath()
        return path.applying(CGAffineTransform(scaleX: rect.width / 300, y: rect.height / 390))
    }
}

private struct HairDetails: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: 70, y: 66))
        path.addQuadCurve(to: CGPoint(x: 148, y: 31), control: CGPoint(x: 94, y: 35))
        path.move(to: CGPoint(x: 81, y: 69))
        path.addQuadCurve(to: CGPoint(x: 143, y: 39), control: CGPoint(x: 111, y: 48))
        path.move(to: CGPoint(x: 163, y: 32))
        path.addQuadCurve(to: CGPoint(x: 225, y: 66), control: CGPoint(x: 205, y: 39))
        path.move(to: CGPoint(x: 160, y: 40))
        path.addQuadCurve(to: CGPoint(x: 215, y: 68), control: CGPoint(x: 188, y: 48))
        path.move(to: CGPoint(x: 44, y: 182))
        path.addQuadCurve(to: CGPoint(x: 58, y: 236), control: CGPoint(x: 40, y: 216))
        path.move(to: CGPoint(x: 256, y: 182))
        path.addQuadCurve(to: CGPoint(x: 242, y: 236), control: CGPoint(x: 260, y: 216))
        return path.applying(CGAffineTransform(scaleX: rect.width / 300, y: rect.height / 390))
    }
}

private struct ShirtShape: Shape {
    let isBack: Bool

    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: 86, y: 339))
        path.addQuadCurve(to: CGPoint(x: 150, y: isBack ? 350 : 362), control: CGPoint(x: 110, y: isBack ? 353 : 365))
        path.addQuadCurve(to: CGPoint(x: 214, y: 339), control: CGPoint(x: 190, y: isBack ? 353 : 365))
        path.addCurve(to: CGPoint(x: 274, y: 385), control1: CGPoint(x: 246, y: 350), control2: CGPoint(x: 265, y: 364))
        path.addLine(to: CGPoint(x: 26, y: 385))
        path.addCurve(to: CGPoint(x: 86, y: 339), control1: CGPoint(x: 35, y: 364), control2: CGPoint(x: 54, y: 350))
        path.closeSubpath()
        return path.applying(CGAffineTransform(scaleX: rect.width / 300, y: rect.height / 390))
    }
}

private struct CollarShape: Shape {
    let isBack: Bool

    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: 86, y: 339))
        if isBack {
            path.addQuadCurve(to: CGPoint(x: 150, y: 350), control: CGPoint(x: 110, y: 353))
            path.addQuadCurve(to: CGPoint(x: 214, y: 339), control: CGPoint(x: 190, y: 353))
            path.addLine(to: CGPoint(x: 222, y: 345))
            path.addQuadCurve(to: CGPoint(x: 150, y: 359), control: CGPoint(x: 193, y: 362))
            path.addQuadCurve(to: CGPoint(x: 78, y: 345), control: CGPoint(x: 107, y: 362))
        } else {
            path.addQuadCurve(to: CGPoint(x: 150, y: 362), control: CGPoint(x: 110, y: 365))
            path.addLine(to: CGPoint(x: 127, y: 378))
            path.addLine(to: CGPoint(x: 98, y: 357))
            path.closeSubpath()
            path.move(to: CGPoint(x: 214, y: 339))
            path.addQuadCurve(to: CGPoint(x: 150, y: 362), control: CGPoint(x: 190, y: 365))
            path.addLine(to: CGPoint(x: 173, y: 378))
            path.addLine(to: CGPoint(x: 202, y: 357))
        }
        path.closeSubpath()
        return path.applying(CGAffineTransform(scaleX: rect.width / 300, y: rect.height / 390))
    }
}

private struct FaceBlush: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.addEllipse(in: CGRect(x: 76, y: 192, width: 38, height: 23))
        path.addEllipse(in: CGRect(x: 186, y: 192, width: 38, height: 23))
        return path.applying(CGAffineTransform(scaleX: rect.width / 300, y: rect.height / 390))
    }
}

private enum HeadSide {
    case front, back

    var title: String { self == .front ? "正面" : "背面" }
    var areas: [PainArea] {
        switch self {
        case .front:
            return [.crown, .foreheadRight, .foreheadCenter, .foreheadLeft,
                    .templeRight, .eyeRight, .eyeLeft, .templeLeft, .jawRight, .jawLeft]
        case .back:
            return [.crown, .backUpperLeft, .backUpperRight, .occipitalLeft,
                    .occipitalCenter, .occipitalRight, .neckLeft, .neckRight]
        }
    }
}

private enum HeadOutline: Shape {
    case head, backHead, neck, ears

    func path(in rect: CGRect) -> Path {
        var path = Path()
        switch self {
        case .head:
            path.move(to: CGPoint(x: 150, y: 24))
            path.addCurve(to: CGPoint(x: 53, y: 123), control1: CGPoint(x: 81, y: 24), control2: CGPoint(x: 53, y: 65))
            path.addCurve(to: CGPoint(x: 70, y: 231), control1: CGPoint(x: 52, y: 173), control2: CGPoint(x: 53, y: 207))
            path.addCurve(to: CGPoint(x: 150, y: 300), control1: CGPoint(x: 92, y: 271), control2: CGPoint(x: 113, y: 300))
            path.addCurve(to: CGPoint(x: 230, y: 231), control1: CGPoint(x: 187, y: 300), control2: CGPoint(x: 208, y: 271))
            path.addCurve(to: CGPoint(x: 247, y: 123), control1: CGPoint(x: 247, y: 207), control2: CGPoint(x: 248, y: 173))
            path.addCurve(to: CGPoint(x: 150, y: 24), control1: CGPoint(x: 247, y: 65), control2: CGPoint(x: 219, y: 24))
            path.closeSubpath()
        case .backHead:
            return HairShape().path(in: rect)
        case .neck:
            path.move(to: CGPoint(x: 106, y: 263))
            path.addCurve(to: CGPoint(x: 88, y: 338), control1: CGPoint(x: 108, y: 310), control2: CGPoint(x: 106, y: 328))
            path.addCurve(to: CGPoint(x: 26, y: 385), control1: CGPoint(x: 54, y: 351), control2: CGPoint(x: 35, y: 364))
            path.addLine(to: CGPoint(x: 274, y: 385))
            path.addCurve(to: CGPoint(x: 212, y: 338), control1: CGPoint(x: 265, y: 364), control2: CGPoint(x: 246, y: 351))
            path.addCurve(to: CGPoint(x: 194, y: 263), control1: CGPoint(x: 194, y: 328), control2: CGPoint(x: 192, y: 310))
            path.closeSubpath()
        case .ears:
            path.addEllipse(in: CGRect(x: 38, y: 144, width: 35, height: 57))
            path.addEllipse(in: CGRect(x: 227, y: 144, width: 35, height: 57))
        }
        return path.applying(CGAffineTransform(scaleX: rect.width / 300, y: rect.height / 390))
    }
}

struct HeadRegion: Shape {
    let area: PainArea
    var isBack = false

    func path(in rect: CGRect) -> Path {
        let bounds: CGRect
        let outline: HeadOutline
        switch area {
        case .crown: bounds = CGRect(x: 0, y: 0, width: 300, height: 77); outline = isBack ? .backHead : .head
        case .foreheadRight: bounds = CGRect(x: 0, y: 77, width: 115, height: 49); outline = .head
        case .foreheadCenter: bounds = CGRect(x: 115, y: 77, width: 70, height: 49); outline = .head
        case .foreheadLeft: bounds = CGRect(x: 185, y: 77, width: 115, height: 49); outline = .head
        case .templeRight: bounds = CGRect(x: 0, y: 126, width: 90, height: 102); outline = .head
        case .eyeRight: bounds = CGRect(x: 90, y: 126, width: 60, height: 102); outline = .head
        case .eyeLeft: bounds = CGRect(x: 150, y: 126, width: 60, height: 102); outline = .head
        case .templeLeft: bounds = CGRect(x: 210, y: 126, width: 90, height: 102); outline = .head
        case .jawRight: bounds = CGRect(x: 0, y: 228, width: 150, height: 76); outline = .head
        case .jawLeft: bounds = CGRect(x: 150, y: 228, width: 150, height: 76); outline = .head
        case .backUpperLeft: bounds = CGRect(x: 0, y: 77, width: 150, height: 80); outline = .backHead
        case .backUpperRight: bounds = CGRect(x: 150, y: 77, width: 150, height: 80); outline = .backHead
        case .occipitalLeft: bounds = CGRect(x: 0, y: 157, width: 115, height: 122); outline = .backHead
        case .occipitalCenter: bounds = CGRect(x: 115, y: 157, width: 70, height: 122); outline = .backHead
        case .occipitalRight: bounds = CGRect(x: 185, y: 157, width: 115, height: 122); outline = .backHead
        case .neckLeft: bounds = CGRect(x: 65, y: 263, width: 85, height: 86); outline = .neck
        case .neckRight: bounds = CGRect(x: 150, y: 263, width: 85, height: 86); outline = .neck
        }
        let transform = CGAffineTransform(scaleX: rect.width / 300, y: rect.height / 390)
        let region = Path(bounds).applying(transform)
        let clipped = region.cgPath.intersection(outline.path(in: rect).cgPath)
        if area == .neckLeft || area == .neckRight {
            return Path(clipped
                .subtracting(HeadOutline.backHead.path(in: rect).cgPath)
                .subtracting(ShirtShape(isBack: true).path(in: rect).cgPath))
        }
        return Path(clipped)
    }
}

private struct FaceDetails: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: 100, y: 154))
        path.addQuadCurve(to: CGPoint(x: 132, y: 154), control: CGPoint(x: 116, y: 146))
        path.move(to: CGPoint(x: 168, y: 154))
        path.addQuadCurve(to: CGPoint(x: 200, y: 154), control: CGPoint(x: 184, y: 146))
        path.move(to: CGPoint(x: 103, y: 177))
        path.addQuadCurve(to: CGPoint(x: 130, y: 177), control: CGPoint(x: 116, y: 187))
        path.move(to: CGPoint(x: 170, y: 177))
        path.addQuadCurve(to: CGPoint(x: 197, y: 177), control: CGPoint(x: 184, y: 187))
        path.move(to: CGPoint(x: 150, y: 182))
        path.addQuadCurve(to: CGPoint(x: 145, y: 213), control: CGPoint(x: 148, y: 202))
        path.addQuadCurve(to: CGPoint(x: 155, y: 213), control: CGPoint(x: 150, y: 217))
        path.move(to: CGPoint(x: 139, y: 242))
        path.addQuadCurve(to: CGPoint(x: 161, y: 242), control: CGPoint(x: 150, y: 248))
        return path.applying(CGAffineTransform(scaleX: rect.width / 300, y: rect.height / 390))
    }
}

#Preview {
    DiaryRootView()
}
