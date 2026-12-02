import SwiftUI
import UniformTypeIdentifiers

struct DiaryExportView: View {
    let diary: DiaryData
    @Environment(\.dismiss) private var dismiss
    @State private var start = Date()
    @State private var end = Date()
    @State private var report: SharedDiaryPDF?
    @State private var isGenerating = false
    @State private var errorMessage: String?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    GroupBox("导出日期范围") {
                        DatePicker("开始日期", selection: $start, in: ...Date(), displayedComponents: .date)
                            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                        DatePicker("结束日期", selection: $end, in: ...Date(), displayedComponents: .date)
                            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                        if startOfEnd < startOfStart {
                            Text("结束日期不能早于开始日期。").foregroundStyle(.red)
                        }
                        Text("包含首尾日期；跨天发作只要与所选日期重叠就会导出，且只列一次。")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                    .disabled(isGenerating)
                    GroupBox {
                        Button(isGenerating ? "正在生成…" : "生成 PDF 报告") {
                            generateReport()
                        }
                        .buttonStyle(SketchButtonStyle(fill: SketchPalette.yellow))
                        .disabled(isGenerating || startOfEnd < startOfStart)
                        .accessibilityIdentifier("generate-pdf")
                        if isGenerating { ProgressView() }
                        if let report = report {
                            ShareLink(item: report, preview: SharePreview("头痛日记", image: Image(systemName: "doc.text"))) {
                                Label("分享 PDF 给医生", systemImage: "square.and.arrow.up")
                            }
                            .buttonStyle(SketchButtonStyle(fill: SketchPalette.mint))
                            .accessibilityIdentifier("share-pdf")
                        }
                    }
                    GroupBox("隐私提醒") {
                        Text("PDF 包含所选范围内的起止时间、疼痛程度、部位、症状、诱因、用药、缓解方式和备注。未填写与正在计时的记录会明确标注。")
                        Text("报告在本机生成，只有你主动分享后才会发送。请核对接收人，谨慎分享健康信息。")
                        Text("报告仅供医生问诊参考，不能替代专业诊断。")
                    }
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                }
                .padding()
            }
            .sketchScreen()
            .navigationTitle("导出日记")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("完成") { dismiss() }
                        .disabled(isGenerating)
                }
            }
            .onChange(of: start) { _ in report = nil }
            .onChange(of: end) { _ in report = nil }
            .interactiveDismissDisabled(isGenerating)
            .alert(
                "导出失败",
                isPresented: Binding(
                    get: { errorMessage != nil },
                    set: { if !$0 { errorMessage = nil } }
                )
            ) {
                Button("知道了", role: .cancel) { errorMessage = nil }
            } message: {
                Text(errorMessage ?? "")
            }
        }
    }

    private var startOfStart: Date { Calendar.current.startOfDay(for: start) }
    private var startOfEnd: Date { Calendar.current.startOfDay(for: end) }

    private func generateReport() {
        isGenerating = true
        report = nil
        let diary = diary
        let from = start
        let through = end
        let now = Date()
        let calendar = Calendar.current
        Task {
            do {
                let data = try await Task.detached(priority: .userInitiated) {
                    try DiaryPDFReport.make(diary: diary, from: from, through: through, now: now, calendar: calendar)
                }.value
                report = SharedDiaryPDF(data: data)
            } catch {
                errorMessage = error.localizedDescription
            }
            isGenerating = false
        }
    }
}

private struct SharedDiaryPDF: Transferable {
    let data: Data

    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .pdf) { $0.data }
            .suggestedFileName("头痛日记.pdf")
    }
}
