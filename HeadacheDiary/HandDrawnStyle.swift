import SwiftUI

#if canImport(UIKit)
    import UIKit
#elseif canImport(AppKit)
    import AppKit
#endif

enum SketchPalette {
    static let paper = adaptive((0.98, 0.96, 0.92), (0.12, 0.12, 0.11))
    static let card = adaptive((1.00, 0.99, 0.96), (0.19, 0.18, 0.17))
    static let ink = adaptive((0.19, 0.18, 0.18), (0.95, 0.93, 0.88))
    static let secondaryInk = adaptive((0.39, 0.37, 0.35), (0.76, 0.73, 0.69))
    static let mint = adaptive((0.83, 0.91, 0.82), (0.23, 0.32, 0.26))
    static let yellow = adaptive((0.98, 0.88, 0.57), (0.37, 0.30, 0.16))
    static let pink = adaptive((0.95, 0.80, 0.82), (0.36, 0.23, 0.28))
    static let lavender = adaptive((0.88, 0.84, 0.94), (0.29, 0.25, 0.37))
    static let blue = adaptive((0.82, 0.90, 0.93), (0.22, 0.30, 0.35))

    private static func adaptive(_ light: (Double, Double, Double), _ dark: (Double, Double, Double)) -> Color {
        #if canImport(UIKit)
            return Color(
                uiColor: UIColor { traits in
                    let rgb = traits.userInterfaceStyle == .dark ? dark : light
                    return UIColor(red: rgb.0, green: rgb.1, blue: rgb.2, alpha: 1)
                })
        #else
            return Color(
                nsColor: NSColor(name: nil) { appearance in
                    let rgb = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? dark : light
                    return NSColor(srgbRed: rgb.0, green: rgb.1, blue: rgb.2, alpha: 1)
                })
        #endif
    }
}

struct SketchOutline: Shape {
    func path(in bounds: CGRect) -> Path {
        let rect = bounds.insetBy(dx: 2, dy: 2)
        guard rect.width > 0, rect.height > 0 else { return Path() }
        let r = min(18, min(rect.width, rect.height) / 4)
        let x = rect.minX
        let y = rect.minY
        let right = rect.maxX
        let bottom = rect.maxY
        var path = Path()
        path.move(to: CGPoint(x: x + r, y: y + 0.7))
        path.addCurve(
            to: CGPoint(x: right - r, y: y + 1),
            control1: CGPoint(x: rect.midX - r, y: y - 0.6),
            control2: CGPoint(x: rect.midX + r, y: y + 1.8))
        path.addQuadCurve(to: CGPoint(x: right - 0.6, y: y + r), control: CGPoint(x: right, y: y))
        path.addCurve(
            to: CGPoint(x: right - 1, y: bottom - r),
            control1: CGPoint(x: right + 0.5, y: rect.midY - r),
            control2: CGPoint(x: right - 1.6, y: rect.midY + r))
        path.addQuadCurve(to: CGPoint(x: right - r, y: bottom - 0.6), control: CGPoint(x: right, y: bottom))
        path.addCurve(
            to: CGPoint(x: x + r, y: bottom - 1),
            control1: CGPoint(x: rect.midX + r, y: bottom + 0.6),
            control2: CGPoint(x: rect.midX - r, y: bottom - 1.7))
        path.addQuadCurve(to: CGPoint(x: x + 0.8, y: bottom - r), control: CGPoint(x: x, y: bottom))
        path.addCurve(
            to: CGPoint(x: x + 0.5, y: y + r),
            control1: CGPoint(x: x - 0.5, y: rect.midY + r),
            control2: CGPoint(x: x + 1.8, y: rect.midY - r))
        path.addQuadCurve(to: CGPoint(x: x + r, y: y + 0.7), control: CGPoint(x: x, y: y))
        path.closeSubpath()
        return path
    }
}

struct SketchCardBackground: View {
    var fill: Color = SketchPalette.card

    var body: some View {
        SketchOutline()
            .fill(fill)
            .shadow(color: SketchPalette.ink.opacity(0.10), radius: 0, x: 2, y: 3)
            .overlay {
                SketchOutline()
                    .stroke(
                        SketchPalette.ink.opacity(0.80),
                        style: StrokeStyle(lineWidth: 1.2, lineCap: .round, lineJoin: .round))
            }
            .overlay {
                SketchOutline()
                    .stroke(
                        SketchPalette.ink.opacity(0.13),
                        style: StrokeStyle(lineWidth: 0.7, lineCap: .round, dash: [9, 4, 3, 8])
                    )
                    .offset(x: 0.8, y: 0.6)
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

private struct SketchPaperBackground: View {
    var body: some View {
        SketchPalette.paper
            .overlay {
                Canvas { context, size in
                    for row in stride(from: 10, to: Int(size.height), by: 28) {
                        for column in stride(from: 8, to: Int(size.width), by: 28) {
                            let x = column + ((row / 28).isMultiple(of: 2) ? 1 : 0)
                            let dot = CGRect(x: CGFloat(x), y: CGFloat(row), width: 0.8, height: 0.8)
                            context.fill(Path(ellipseIn: dot), with: .color(SketchPalette.ink.opacity(0.05)))
                        }
                    }
                }
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

private struct SketchScreenStyle: ViewModifier {
    func body(content: Content) -> some View {
        content
            .font(.system(.body, design: .rounded))
            .foregroundStyle(SketchPalette.ink, SketchPalette.secondaryInk)
            .tint(SketchPalette.ink)
            .background { SketchPaperBackground().ignoresSafeArea() }
            .groupBoxStyle(SketchGroupBoxStyle())
            #if canImport(UIKit)
                .navigationBarTitleDisplayMode(.inline)
                .toolbarBackground(SketchPalette.paper, for: .navigationBar, .tabBar)
                .toolbarBackground(.visible, for: .navigationBar, .tabBar)
            #endif
    }
}

struct SketchGroupBoxStyle: GroupBoxStyle {
    func makeBody(configuration: Configuration) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            configuration.label
                .font(.system(.headline, design: .rounded))
            configuration.content
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(18)
        .background { SketchCardBackground() }
    }
}

struct SketchButtonStyle: ButtonStyle {
    var fill: Color = SketchPalette.yellow
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(.headline, design: .rounded))
            .foregroundStyle(SketchPalette.ink)
            .frame(maxWidth: .infinity, minHeight: 48)
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background { SketchCardBackground(fill: fill) }
            .opacity(isEnabled ? (configuration.isPressed ? 0.72 : 1) : 0.45)
            .scaleEffect(configuration.isPressed ? 0.985 : 1)
    }
}

struct SketchTextFieldStyle: TextFieldStyle {
    func _body(configuration: TextField<Self._Label>) -> some View {
        configuration
            .padding(12)
            .frame(minHeight: 48)
            .background { SketchCardBackground(fill: SketchPalette.paper) }
    }
}

struct SketchHeadSticker: View {
    let name: String

    var body: some View {
        Image(name)
            .resizable()
            .scaledToFit()
            .clipShape(RoundedRectangle(cornerRadius: 22))
            .padding(5)
            .background { SketchCardBackground(fill: .white) }
            .rotationEffect(.degrees(-4))
            .accessibilityHidden(true)
            .allowsHitTesting(false)
    }
}

struct SketchCheckmark: View {
    let isSelected: Bool

    var body: some View {
        SketchOutline()
            .fill(isSelected ? SketchPalette.mint : SketchPalette.card)
            .overlay { SketchOutline().stroke(SketchPalette.ink, lineWidth: 1.2) }
            .overlay {
                if isSelected {
                    Path { path in
                        path.move(to: CGPoint(x: 5, y: 11))
                        path.addLine(to: CGPoint(x: 9, y: 15))
                        path.addLine(to: CGPoint(x: 17, y: 6))
                    }
                    .stroke(SketchPalette.ink, style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
                }
            }
            .frame(width: 22, height: 22)
            .accessibilityHidden(true)
    }
}

extension View {
    func sketchScreen() -> some View {
        modifier(SketchScreenStyle())
    }

    func sketchCard(fill: Color = SketchPalette.card) -> some View {
        background { SketchCardBackground(fill: fill) }
    }

    func sketchListRow(fill: Color = SketchPalette.card) -> some View {
        padding(16)
            .sketchCard(fill: fill)
            .listRowBackground(Color.clear)
            .listRowSeparator(.hidden)
            .listRowInsets(EdgeInsets(top: 7, leading: 16, bottom: 7, trailing: 16))
    }
}
