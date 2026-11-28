import SwiftUI
import PhotosUI

// MARK: - 外观设置

struct AppearanceSettingsSection: View {
    @EnvironmentObject var store: ChatStore
    @State var photoItem: PhotosPickerItem?

    var body: some View {
        VStack(spacing: 0) {
            SettingsCard(title: "全局背景") {
                Picker("背景类型", selection: $store.settings.backgroundKind) {
                    ForEach(BackgroundKind.allCases) { kind in
                        Text(kind.label).tag(kind)
                    }
                }
                .pickerStyle(.segmented)

                if store.settings.backgroundKind == .color {
                    ColorPicker(
                        "背景颜色",
                        selection: Binding(
                            get: { Color(hex: store.settings.backgroundColorHex) },
                            set: { store.settings.backgroundColorHex = $0.hexString }
                        ),
                        supportsOpacity: false
                    )
                } else {
                    PhotosPicker(selection: $photoItem, matching: .images) {
                        Label("选择背景图片", systemImage: "photo")
                    }
                    if store.settings.backgroundImageData != nil {
                        Button("移除背景图片", role: .destructive) {
                            store.settings.backgroundImageData = nil
                            store.settings.backgroundKind = .color
                            store.persistSettings()
                        }
                    }
                }
                Text("背景对会话列表、聊天页、全部设置页全局生效，玻璃组件自动跟随背景实时模糊。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            SettingsCard(title: "液态玻璃参数（实时预览）") {
                VStack(alignment: .leading, spacing: 6) {
                    Text("模糊半径：\(String(format: "%.0f", store.settings.glassBlur))")
                    Slider(value: $store.settings.glassBlur, in: 0...40, step: 1)
                    Text("透明度：\(String(format: "%.2f", store.settings.glassOpacity))")
                    Slider(value: $store.settings.glassOpacity, in: 0...1, step: 0.05)
                    Text("高光强度：\(String(format: "%.2f", store.settings.glassHighlight))")
                    Slider(value: $store.settings.glassHighlight, in: 0...1, step: 0.05)
                    Text("边缘羽化：\(String(format: "%.2f", store.settings.glassFeather))")
                    Slider(value: $store.settings.glassFeather, in: 0...1, step: 0.05)
                }

                GlassPanel(cornerRadius: 18, padding: 14) {
                    Text("玻璃效果预览")
                        .font(.subheadline)
                        .foregroundStyle(.primary)
                }
            }

            SettingsCard(title: "消息气泡") {
                Toggle("消息气泡毛玻璃效果", isOn: $store.settings.frostedBubbles)
                ColorPicker(
                    "己方气泡颜色",
                    selection: Binding(
                        get: { Color(hex: store.settings.myBubbleHex) },
                        set: { store.settings.myBubbleHex = $0.hexString }
                    ),
                    supportsOpacity: false
                )
                ColorPicker(
                    "对方气泡颜色",
                    selection: Binding(
                        get: { Color(hex: store.settings.theirBubbleHex) },
                        set: { store.settings.theirBubbleHex = $0.hexString }
                    ),
                    supportsOpacity: false
                )
            }

            SettingsCard(title: "显示模式") {
                Picker("外观模式", selection: $store.settings.darkMode) {
                    Text("深色").tag(true)
                    Text("浅色").tag(false)
                }
                .pickerStyle(.segmented)
            }
        }
        .onChange(of: photoItem) { _, newItem in
            Task {
                if let data = try? await newItem?.loadTransferable(type: Data.self) {
                    store.settings.backgroundImageData = data
                    store.settings.backgroundKind = .image
                    store.persistSettings()
                }
            }
        }
    }
}
