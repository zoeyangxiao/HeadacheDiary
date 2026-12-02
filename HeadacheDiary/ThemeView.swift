import SwiftUI

#if canImport(UIKit)
import UIKit

struct AppIconChoice: Identifiable {
    let id: String
    let title: String

    var alternateName: String? { id == "Sunny" ? nil : "Brain\(id)" }
    var previewName: String { "Preview\(id)" }

    static let all: [AppIconChoice] = [
        .init(id: "Sunny", title: "晴天"),
        .init(id: "Prickly", title: "小刺猬"),
        .init(id: "Soft", title: "软绵绵"),
        .init(id: "Optimistic", title: "小花开了"),
        .init(id: "Stuck", title: "卡住了"),
        .init(id: "Lonely", title: "独处时刻"),
        .init(id: "Yearning", title: "五味杂陈"),
        .init(id: "Cloudy", title: "阴雨天"),
        .init(id: "Ghost", title: "小幽灵"),
        .init(id: "Sore", title: "哎哟"),
        .init(id: "Blurry", title: "迷迷糊糊"),
        .init(id: "Happy", title: "快乐着迷"),
        .init(id: "Glitter", title: "闪闪发光"),
        .init(id: "Thankful", title: "心怀感激"),
        .init(id: "Tense", title: "紧绷绷"),
        .init(id: "Earworm", title: "脑内循环"),
        .init(id: "Empty", title: "放空一下"),
        .init(id: "Creative", title: "灵感调色盘"),
        .init(id: "Missing", title: "脑袋去哪了"),
        .init(id: "Ache", title: "贴个创可贴"),
        .init(id: "Repair", title: "维修中"),
        .init(id: "Error", title: "系统出错"),
        .init(id: "Sigh", title: "叹口气"),
        .init(id: "Garden", title: "脑内花园"),
        .init(id: "Glitch", title: "信号不佳"),
        .init(id: "Storm", title: "脑内风暴"),
        .init(id: "Banana", title: "香蕉时间"),
        .init(id: "Coping", title: "慢慢来"),
        .init(id: "Retrograde", title: "星际漫游"),
        .init(id: "Antsy", title: "坐立不安"),
        .init(id: "Safe", title: "安心"),
        .init(id: "Squashed", title: "挤一挤"),
        .init(id: "Sensitive", title: "敏感的心"),
        .init(id: "Busy", title: "待办好多"),
        .init(id: "Dramatic", title: "小剧场"),
        .init(id: "Everything", title: "都有一点"),
        .init(id: "Gooey", title: "软乎乎"),
        .init(id: "Loud", title: "太吵啦"),
        .init(id: "Haunted", title: "幽灵来访"),
        .init(id: "Full", title: "满负荷"),
        .init(id: "Thinking", title: "想太多"),
        .init(id: "Blank", title: "暂时空白"),
        .init(id: "Fragile", title: "轻拿轻放"),
        .init(id: "World", title: "世界太热闹"),
        .init(id: "Quiet", title: "请勿打扰"),
        .init(id: "Detached", title: "灵魂出窍"),
        .init(id: "Planet", title: "小小星球"),
        .init(id: "Foggy", title: "雾蒙蒙"),
        .init(id: "Refund", title: "先缓一缓"),
        .init(id: "Songs", title: "脑内音乐会"),
        .init(id: "Sparkling", title: "星光点点")
    ]
}

@MainActor
final class AppIconStore: ObservableObject {
    @Published private(set) var currentName = UIApplication.shared.alternateIconName
    @Published private(set) var isChanging = false
    @Published var errorMessage: String?

    var supportsAlternateIcons: Bool { UIApplication.shared.supportsAlternateIcons }

    func refresh() {
        currentName = UIApplication.shared.alternateIconName
    }

    func select(_ icon: AppIconChoice) async {
        guard supportsAlternateIcons else {
            errorMessage = "当前设备或安装版本不支持更换图标，请使用完整构建的 iPhone 或 iPad 版本。"
            return
        }
        guard !isChanging else { return }
        refresh()
        guard currentName != icon.alternateName else { return }
        isChanging = true
        defer { isChanging = false }
        do {
            try await UIApplication.shared.setAlternateIconName(icon.alternateName)
            refresh()
        } catch {
            refresh()
            errorMessage = "系统未能确认桌面图标切换。请返回桌面检查图标，再稍后重试。\n\(error.localizedDescription)"
        }
    }
}

struct ThemeView: View {
    @StateObject private var icons = AppIconStore()
    @Environment(\.scenePhase) private var scenePhase
    @ScaledMetric(relativeTo: .body) private var iconColumnWidth = 94
    private var columns: [GridItem] { [GridItem(.adaptive(minimum: iconColumnWidth), spacing: 12)] }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                VStack(alignment: .leading, spacing: 8) {
                    Text("给今天的自己，换个小脑袋")
                        .font(.title2.bold())
                    Text("选择喜欢的插画，更换手机桌面上的 App 图标。不会影响任何日记记录。")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }

                if let current = AppIconChoice.all.first(where: { $0.alternateName == icons.currentName }) {
                    HStack(spacing: 16) {
                        iconImage(current)
                            .frame(width: 72, height: 72)
                        VStack(alignment: .leading, spacing: 6) {
                            Text("当前图标")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            Text(current.title)
                                .font(.headline)
                                .accessibilityIdentifier("current-app-icon")
                            if icons.currentName != nil {
                                Button("恢复默认图标") {
                                    Task { await icons.select(AppIconChoice.all[0]) }
                                }
                                .font(.subheadline)
                                .accessibilityIdentifier("restore-default-icon")
                            }
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(16)
                    .sketchCard(fill: SketchPalette.mint)
                }

                if icons.isChanging {
                    ProgressView("正在更换图标…")
                        .accessibilityIdentifier("changing-app-icon")
                }
                if !icons.supportsAlternateIcons {
                    Text("当前安装版本不支持更换桌面图标，以下为图标预览。")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }

                Text("心情小脑袋 · \(AppIconChoice.all.count) 款")
                    .font(.headline)
                LazyVGrid(columns: columns, spacing: 12) {
                    ForEach(AppIconChoice.all) { icon in
                        let selected = icons.currentName == icon.alternateName
                        Button {
                            Task { await icons.select(icon) }
                        } label: {
                            VStack(spacing: 8) {
                                iconImage(icon)
                                    .aspectRatio(1, contentMode: .fit)
                                    .overlay(alignment: .bottomTrailing) {
                                        if selected {
                                            SketchCheckmark(isSelected: true)
                                                .padding(4)
                                        }
                                    }
                                Text(icon.title)
                                    .font(.subheadline)
                                    .foregroundStyle(.primary)
                                    .multilineTextAlignment(.center)
                                if icon.alternateName == nil {
                                    Text("默认")
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                }
                            }
                            .padding(10)
                            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                            .sketchCard(fill: selected ? SketchPalette.mint : SketchPalette.card)
                            .overlay {
                                if selected {
                                    SketchOutline()
                                        .stroke(SketchPalette.ink, lineWidth: 2)
                                        .allowsHitTesting(false)
                                }
                            }
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(icon.title)
                        .accessibilityValue(selected ? "当前图标" : "未选择")
                        .accessibilityAddTraits(selected ? .isSelected : [])
                        .accessibilityIdentifier("theme-icon-\(icon.id)")
                    }
                }

                VStack(alignment: .leading, spacing: 6) {
                    Text("切换成功后，iOS 可能会弹出系统提示。图标选择由系统保存，重新打开 App 后仍然有效。")
                    Text("插画：@crazyheadcomics · 素材由用户提供。当前用于个人体验，公开发布前需确认插画授权。")
                }
                .font(.footnote)
                .foregroundStyle(.secondary)
            }
            .padding()
            .disabled(icons.isChanging)
        }
        .sketchScreen()
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { icons.refresh() }
        .onChange(of: scenePhase) { phase in
            if phase == .active { icons.refresh() }
        }
        .alert("图标切换失败", isPresented: Binding(
            get: { icons.errorMessage != nil },
            set: { if !$0 { icons.errorMessage = nil } }
        )) {
            Button("知道了", role: .cancel) { icons.errorMessage = nil }
        } message: {
            Text(icons.errorMessage ?? "")
        }
    }

    private func iconImage(_ icon: AppIconChoice) -> some View {
        Image(icon.previewName)
            .resizable()
            .scaledToFit()
            .clipShape(SketchOutline())
            .overlay { SketchOutline().stroke(SketchPalette.ink.opacity(0.25), lineWidth: 0.7) }
            .accessibilityHidden(true)
    }
}
#endif
