import SwiftUI

// MARK: - 设置卡片容器

struct SettingsCard<Content: View>: View {
    let title: String
    var content: () -> Content

    init(title: String, @ViewBuilder content: @escaping () -> Content) {
        self.title = title
        self.content = content
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.caption.bold())
                .foregroundStyle(.secondary)
                .padding(.leading, 8)
            GlassPanel(cornerRadius: 18, padding: 14) {
                VStack(alignment: .leading, spacing: 14) {
                    content()
                }
            }
        }
        .padding(.horizontal, 14)
        .padding(.bottom, 8)
    }
}

// MARK: - 设置主页（基础 / 进阶 / 外观 三个 Tab）

struct SettingsView: View {
    @EnvironmentObject var store: ChatStore
    @Environment(\.dismiss) private var dismiss
    @State var tab = 0

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                Picker("", selection: $tab) {
                    Text("基础").tag(0)
                    Text("进阶").tag(1)
                    Text("外观").tag(2)
                }
                .pickerStyle(.segmented)
                .padding(14)

                ScrollView {
                    switch tab {
                    case 0: BasicSettingsSection()
                    case 1: AdvancedSettingsSection()
                    default: AppearanceSettingsSection()
                    }
                    Color.clear.frame(height: 24)
                }
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .principal) {
                    Text("设置").font(.headline)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("完成") { dismiss() }
                }
            }
        }
        .onDisappear { store.persistSettings() }
    }
}

// MARK: - 基础设置

struct BasicSettingsSection: View {
    @EnvironmentObject var store: ChatStore
    @State var editingTemplateID: String?
    @State var showTemplateEditor = false

    var body: some View {
        VStack(spacing: 0) {
            SettingsCard(title: "系统提示词模板") {
                ForEach(store.settings.templates) { tpl in
                    HStack(spacing: 10) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(tpl.name).font(.body)
                            Text(tpl.content)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                        Spacer()
                        if tpl.id == store.settings.activeTemplateID {
                            Image(systemName: "checkmark.circle.fill")
                                .foregroundStyle(.blue)
                        }
                        Button {
                            editingTemplateID = tpl.id
                            showTemplateEditor = true
                        } label: {
                            Image(systemName: "pencil")
                                .foregroundStyle(.blue)
                        }
                        .buttonStyle(.plain)
                        Button(role: .destructive) {
                            store.settings.templates.removeAll { $0.id == tpl.id }
                            store.persistSettings()
                        } label: {
                            Image(systemName: "trash")
                                .foregroundStyle(.red)
                        }
                        .buttonStyle(.plain)
                    }
                    .contentShape(Rectangle())
                    .onTapGesture {
                        store.settings.activeTemplateID = tpl.id
                    }
                }
                Button {
                    editingTemplateID = nil
                    showTemplateEditor = true
                } label: {
                    Label("新建模板", systemImage: "plus")
                }
            }

            SettingsCard(title: "发送与对话") {
                Toggle("分段发送（仅按空行拆分）", isOn: $store.settings.segmentedSend)
                if store.settings.segmentedSend {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("单条消息发送间隔：\(String(format: "%.1f", store.settings.segmentInterval)) 秒")
                        Slider(value: $store.settings.segmentInterval, in: 0...10, step: 0.5)
                    }
                }
                Picker("回车行为", selection: $store.settings.enterSends) {
                    Text("发送消息").tag(true)
                    Text("换行").tag(false)
                }
                .pickerStyle(.segmented)
                Toggle("已读回执显示", isOn: $store.settings.readReceipt)
                Toggle("正在输入状态模拟", isOn: $store.settings.typingIndicator)
            }

            SettingsCard(title: "AI 主动发消息") {
                Toggle("开启 AI 主动发消息", isOn: $store.settings.proactiveEnabled)
                if store.settings.proactiveEnabled {
                    Stepper(
                        "触发间隔：\(store.settings.proactiveIntervalMinutes) 分钟",
                        value: $store.settings.proactiveIntervalMinutes,
                        in: 5...1440,
                        step: 5
                    )
                    Text("每隔一段时间，AI 会结合记忆和最近聊天自主判断要不要主动找你，不值得发的时候会保持安静。")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .sheet(isPresented: $showTemplateEditor) {
            TemplateEditorView(templateID: editingTemplateID)
        }
    }
}

// MARK: - 模板编辑器

struct TemplateEditorView: View {
    @EnvironmentObject var store: ChatStore
    @Environment(\.dismiss) private var dismiss
    let templateID: String?

    @State var name = ""
    @State var content = ""

    var body: some View {
        NavigationStack {
            VStack(spacing: 12) {
                TextField("模板名称", text: $name)
                    .padding(10)
                    .background(Color.primary.opacity(0.08))
                    .clipShape(RoundedRectangle(cornerRadius: 10))

                TextEditor(text: $content)
                    .frame(minHeight: 220)
                    .scrollContentBackground(.hidden)
                    .padding(8)
                    .background(Color.primary.opacity(0.08))
                    .clipShape(RoundedRectangle(cornerRadius: 10))

                Spacer()
            }
            .padding(14)
            .navigationTitle(templateID == nil ? "新建模板" : "编辑模板")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("取消") { dismiss() }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("保存") {
                        save()
                        dismiss()
                    }
                    .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
        }
        .onAppear {
            if let id = templateID, let tpl = store.settings.templates.first(where: { $0.id == id }) {
                name = tpl.name
                content = tpl.content
            }
        }
    }

    private func save() {
        let trimmedName = name.trimmingCharacters(in: .whitespaces)
        guard !trimmedName.isEmpty else { return }
        if let id = templateID, let idx = store.settings.templates.firstIndex(where: { $0.id == id }) {
            store.settings.templates[idx].name = trimmedName
            store.settings.templates[idx].content = content
        } else {
            let tpl = PersonaTemplate(name: trimmedName, content: content)
            store.settings.templates.append(tpl)
            store.settings.activeTemplateID = tpl.id
        }
        store.persistSettings()
    }
}
