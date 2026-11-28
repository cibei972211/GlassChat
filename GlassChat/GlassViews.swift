import SwiftUI
import UIKit

// MARK: - 颜色工具

extension Color {
    init(hex: String) {
        let s = hex.trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "#", with: "")
        var value: UInt64 = 0
        Scanner(string: s).scanHexInt64(&value)
        let r, g, b: Double
        if s.count == 6 {
            r = Double((value >> 16) & 0xFF) / 255
            g = Double((value >> 8) & 0xFF) / 255
            b = Double(value & 0xFF) / 255
        } else {
            r = 0.5; g = 0.5; b = 0.5
        }
        self.init(.sRGB, red: r, green: g, blue: b, opacity: 1)
    }

    var hexString: String {
        let ui = UIColor(self)
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        ui.getRed(&r, green: &g, blue: &b, alpha: &a)
        return String(format: "#%02X%02X%02X",
                      Int(r * 255), Int(g * 255), Int(b * 255))
    }
}

// MARK: - 全局背景（纯色 / 本地图片），全页面共用

struct GlobalBackgroundView: View {
    @EnvironmentObject var store: ChatStore

    var body: some View {
        Group {
            if store.settings.backgroundKind == .image,
               let data = store.settings.backgroundImageData,
               let ui = UIImage(data: data) {
                Image(uiImage: ui)
                    .resizable()
                    .scaledToFill()
            } else {
                Color(hex: store.settings.backgroundColorHex)
            }
        }
        .ignoresSafeArea()
    }
}

// MARK: - 液态玻璃面板
// 背景是自己控制的（纯色/图片），所以直接复刻一份背景、按参数模糊，
// 模糊半径真实可控，切换背景后自动跟随。

struct GlassPanel<Content: View>: View {
    @EnvironmentObject var store: ChatStore
    var cornerRadius: CGFloat = 22
    var padding: CGFloat = 12
    var content: () -> Content

    init(
        cornerRadius: CGFloat = 22,
        padding: CGFloat = 12,
        @ViewBuilder content: @escaping () -> Content
    ) {
        self.cornerRadius = cornerRadius
        self.padding = padding
        self.content = content
    }

    var body: some View {
        content()
            .padding(padding)
            .background(
                GeometryReader { geo in
                    let f = geo.frame(in: .global)
                    ZStack {
                        blurredBackdrop(frame: f)
                        Color.primary.opacity(store.settings.glassOpacity * 0.22)
                        LinearGradient(
                            colors: [
                                .white.opacity(store.settings.glassHighlight * 0.45),
                                .clear
                            ],
                            startPoint: .top,
                            endPoint: .center
                        )
                    }
                }
            )
            .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(
                        Color.white.opacity(0.16 + store.settings.glassFeather * 0.12),
                        lineWidth: 0.8 + store.settings.glassFeather
                    )
                    .blur(radius: store.settings.glassFeather * 1.4)
            )
    }

    @ViewBuilder private func blurredBackdrop(frame: CGRect) -> some View {
        let screen = UIScreen.main.bounds
        Group {
            if store.settings.backgroundKind == .image,
               let data = store.settings.backgroundImageData,
               let ui = UIImage(data: data) {
                Image(uiImage: ui)
                    .resizable()
                    .scaledToFill()
            } else {
                Color(hex: store.settings.backgroundColorHex)
            }
        }
        .frame(width: screen.width, height: screen.height)
        .offset(x: -frame.minX, y: -frame.minY)
        .blur(radius: max(0.5, store.settings.glassBlur))
    }
}

// MARK: - 消息气泡形状（带 iMessage 小尾巴）

struct BubbleShape: Shape {
    var isRight: Bool

    func path(in rect: CGRect) -> Path {
        let r: CGFloat = 18
        var p = Path(roundedRect: rect, cornerRadius: r, style: .continuous)

        let tailW: CGFloat = 11
        let tailH: CGFloat = 11
        var tail = Path()
        if isRight {
            tail.move(to: CGPoint(x: rect.maxX - tailW, y: rect.maxY - 1))
            tail.addQuadCurve(
                to: CGPoint(x: rect.maxX + 3, y: rect.maxY + tailH),
                control: CGPoint(x: rect.maxX + 3, y: rect.maxY - 2)
            )
            tail.addQuadCurve(
                to: CGPoint(x: rect.maxX - 2, y: rect.maxY - 1),
                control: CGPoint(x: rect.maxX - 5, y: rect.maxY + tailH * 0.55)
            )
        } else {
            tail.move(to: CGPoint(x: rect.minX + tailW, y: rect.maxY - 1))
            tail.addQuadCurve(
                to: CGPoint(x: rect.minX - 3, y: rect.maxY + tailH),
                control: CGPoint(x: rect.minX - 3, y: rect.maxY - 2)
            )
            tail.addQuadCurve(
                to: CGPoint(x: rect.minX + 2, y: rect.maxY - 1),
                control: CGPoint(x: rect.minX + 5, y: rect.maxY + tailH * 0.55)
            )
        }
        p.addPath(tail)
        return p
    }
}

// MARK: - 正在输入指示器

struct TypingIndicatorView: View {
    @State var phase = 0
    private let timer = Timer.publish(every: 0.35, on: .main, in: .common).autoconnect()

    var body: some View {
        HStack(spacing: 5) {
            ForEach(0..<3, id: \.self) { i in
                Circle()
                    .fill(Color.primary.opacity(phase == i ? 0.85 : 0.3))
                    .frame(width: 7, height: 7)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .background(Color.primary.opacity(0.12))
        .clipShape(BubbleShape(isRight: false))
        .onReceive(timer) { _ in
            phase = (phase + 1) % 3
        }
    }
}
