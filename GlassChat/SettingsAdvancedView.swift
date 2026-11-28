import SwiftUI
import PhotosUI

// MARK: - 进阶设置

struct AdvancedSettingsSection: View {
    @EnvironmentObject var store: ChatStore

    @State var showImport = false
    @State var showExportAll = false
    @State var exportAllData: Data?
    @State var showBackup = false
    @State var backupData: Data?
    @State var showRestore = false
    @State var resultMessage = ""
    @State var showResult = false

    var body: some View {
        VStack(spacing: 0) {
            SettingsCard(title: "记忆系统") {
                Picker("记忆模式", selection: $store.settings.memoryMode) {
                    ForEach(MemoryMode.allCases) { mode in
                        Text(mode.label).tag(mode)
                    }
                }
                .pickerStyle(.segmented)

                Text(store.settings.memoryMode == .external
                     ? "独立轻量模型负责提取和召回记忆，不占主模型思考额度。"
                     : "主模型通过函数调用自主读写记忆，判断更准但消耗主模型额度。")
                    .font(.caption)
                    .foregroundStyle(.secondary)

                Toggle("主模型与记忆模型共用 API 配置", isOn: $store.settings.shareAPI)

                apiForm(title: "主模型 API 配置", config: $store.settings.api)

                if !store.settings.shareAPI {
                    apiForm(title: "记忆模型 API 配置", config: $store.settings.memoryAPI)
                }

                NavigationLink {
                    MemoryManagerView()
                } label: {
                    Label("记忆库管理", systemImage: "brain")
                }

                Stepper(
                    "单次回复召回条数：\(store.settings.recallCount)",
                    value: $store.settings.recallCount,
                    in: 1...20
                )
                Stepper(
                    "召回时间范围：\(store.settings.recallDays) 天",
                    value: $store.settings.recallDays,
                    in: 1...365
                )
            }

            SettingsCard(title: "自动日记") {
                Toggle("开启自动日记", isOn: $store.settings.diaryEnabled)
                Text("每天自动把当天聊天整理成日记，最近 5 篇会拼进系统提示词作为 AI 的长期认知参考。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Text("日记风格提示词")
                    .font(.caption.bold())
                TextEditor(text: $store.settings.diaryStyle)
                    .frame(minHeight: 80)
                    .scrollContentBackground(.hidden)
                    .padding(6)
                    .background(Color.primary.opacity(0.08))
                    .clipShape(RoundedRectangle(cornerRadius: 10))

                NavigationLink {
                    DiaryLibraryView()
                } label: {
                    Label("日记库", systemImage: "book")
                }
            }

            SettingsCard(title: "聊天记录与数据") {
                Button {
                    showImport = true
                } label: {
                    Label("导入聊天记录（JSON）", systemImage: "square.and.arrow.down")
                }
                Button {
                    exportAllData = store.exportAllConversations()
                    if exportAllData != nil { showExportAll = true }
                } label: {
                    Label("导出全部会话（JSON）", systemImage: "square.and.arrow.up")
                }
                Button {
                    backupData = store.backup()
                    if backupData != nil { showBackup = true }
                } label: {
                    Label("本地数据备份", systemImage: "externaldrive")
                }
                Button {
                    showRestore = true
                } label: {
                    Label("从备份恢复", systemImage: "arrow.clockwise")
                }
                Text("支持 DeepSeek 官方导出的聊天记录 JSON，也支持本应用导出的格式。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .fileImporter(isPresented: $showImport, allowedContentTypes: [.json]) { result in
            if case .success(let url) = result {
                let access = url.startAccessingSecurityScopedResource()
                let data = try? Data(contentsOf: url)
                if access { url.stopAccessingSecurityScopedResource() }
                if let data {
                    let n = store.importJSON(data)
                    resultMessage = n > 0 ? "成功导入 \(n) 个会话" : "没读到有效的聊天记录，检查一下文件格式"
                } else {
                    resultMessage = "文件读取失败"
                }
                showResult = true
            }
        }
        .fileExporter(
            isPresented: $showExportAll,
            document: exportAllData.map { JSONFileDocument(data: $0) },
            contentType: .json,
            defaultFileName: "glasschat-conversations.json"
        ) { _ in exportAllData = nil }
        .fileExporter(
            isPresented: $showBackup,
            document: backupData.map { JSONFileDocument(data: $0) },
            contentType: .json,
            defaultFileName: "glasschat-backup.json"
        ) { _ in backupData = nil }
        .fileImporter(isPresented: $showRestore, allowedContentTypes: [.json]) { result in
            if case .success(let url) = result {
                let access = url.startAccessingSecurityScopedResource()
                let data = try? Data(contentsOf: url)
                if access { url.stopAccessingSecurityScopedResource() }
                if let data, store.restore(data) {
                    resultMessage = "恢复完成"
                } else {
                    resultMessage = "备份文件解析失败"
                }
                showResult = true
            }
        }
        .alert("提示", isPresented: $showResult) {
            Button("好的", role: .cancel) {}
        } message: {
            Text(resultMessage)
        }
    }

    // MARK: API 配置表单

    private func apiForm(title: String, config: Binding<APIConfig>) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(.caption.bold())
            TextField("接口地址（如 https://api.deepseek.com/v1）", text: config.baseURL)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .padding(8)
                .background(Color.primary.opacity(0.08))
                .clipShape(RoundedRectangle(cornerRadius: 8))
            SecureField("API Key", text: config.apiKey)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .padding(8)
                .background(Color.primary.opacity(0.08))
                .clipShape(RoundedRectangle(cornerRadius: 8))
            TextField("模型名称（如 deepseek-chat）", text: config.modelName)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .padding(8)
                .background(Color.primary.opacity(0.08))
                .clipShape(RoundedRectangle(cornerRadius: 8))
            Stepper(
                "Token 上限：\(config.wrappedValue.maxTokens)",
                value: config.maxTokens,
                in: 256...32768,
                step: 256
            )
        }
    }
}
