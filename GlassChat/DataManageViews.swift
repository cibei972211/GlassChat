import SwiftUI

// MARK: - 记忆库管理

struct MemoryManagerView: View {
    @EnvironmentObject var store: ChatStore

    @State var editingMemoryID: String?
    @State var editText = ""
    @State var showEditAlert = false
    @State var showExport = false
    @State var exportData: Data?

    var body: some View {
        ScrollView {
            VStack(spacing: 8) {
                if store.memories.isEmpty {
                    Text("还没有记忆条目。聊过之后，记忆会自动积累起来。")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .padding(.top, 40)
                }
                ForEach(store.memories) { entry in
                    GlassPanel(cornerRadius: 14, padding: 12) {
                        VStack(alignment: .leading, spacing: 6) {
                            Text(entry.content)
                                .font(.body)
                            HStack {
                                Text("\(entry.source.isEmpty ? "手动" : entry.source) · \(entry.createdAt.formatted(date: .abbreviated, time: .omitted))")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                Spacer()
                                Button("编辑") {
                                    editingMemoryID = entry.id
                                    editText = entry.content
                                    showEditAlert = true
                                }
                                .font(.caption)
                                Button(role: .destructive) {
                                    store.deleteMemory(id: entry.id)
                                } label: {
                                    Image(systemName: "trash")
                                        .font(.caption)
                                }
                            }
                        }
                    }
                    .padding(.horizontal, 14)
                }
            }
        }
        .navigationTitle("记忆库（\(store.memories.count) 条）")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    exportData = store.exportMemories()
                    if exportData != nil { showExport = true }
                } label: {
                    Image(systemName: "square.and.arrow.up")
                }
            }
        }
        .alert("编辑记忆", isPresented: $showEditAlert) {
            TextField("记忆内容", text: $editText)
            Button("保存") {
                if let id = editingMemoryID {
                    store.updateMemory(id: id, content: editText)
                }
            }
            Button("取消", role: .cancel) {}
        }
        .fileExporter(
            isPresented: $showExport,
            document: exportData.map { JSONFileDocument(data: $0) },
            contentType: .json,
            defaultFileName: "glasschat-memories.json"
        ) { _ in exportData = nil }
    }
}

// MARK: - 日记库

struct DiaryLibraryView: View {
    @EnvironmentObject var store: ChatStore

    @State var editingDiary: DiaryEntry?
    @State var editText = ""
    @State var showEditor = false
    @State var showExport = false
    @State var exportData: Data?

    private var sortedDiaries: [DiaryEntry] {
        store.diaries.sorted { $0.day > $1.day }
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 8) {
                if store.diaries.isEmpty {
                    Text("还没有日记。开启自动日记后，每天会生成一篇。")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .padding(.top, 40)
                }
                ForEach(sortedDiaries) { diary in
                    GlassPanel(cornerRadius: 14, padding: 12) {
                        VStack(alignment: .leading, spacing: 6) {
                            Text(diary.day)
                                .font(.caption.bold())
                                .foregroundStyle(.secondary)
                            Text(diary.content)
                                .font(.body)
                                .lineLimit(4)
                            HStack {
                                Spacer()
                                Button("编辑") {
                                    editingDiary = diary
                                    editText = diary.content
                                    showEditor = true
                                }
                                .font(.caption)
                                Button {
                                    exportData = try? JSONEncoder().encode([diary])
                                    if exportData != nil { showExport = true }
                                } label: {
                                    Image(systemName: "square.and.arrow.up")
                                        .font(.caption)
                                }
                                Button(role: .destructive) {
                                    store.deleteDiary(id: diary.id)
                                } label: {
                                    Image(systemName: "trash")
                                        .font(.caption)
                                }
                            }
                        }
                    }
                    .padding(.horizontal, 14)
                }
            }
        }
        .navigationTitle("日记库（\(store.diaries.count) 篇）")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $showEditor) {
            NavigationStack {
                TextEditor(text: $editText)
                    .scrollContentBackground(.hidden)
                    .padding(14)
                    .navigationTitle(editingDiary?.day ?? "编辑日记")
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement: .topBarLeading) {
                            Button("取消") { showEditor = false }
                        }
                        ToolbarItem(placement: .topBarTrailing) {
                            Button("保存") {
                                if let diary = editingDiary {
                                    store.updateDiary(id: diary.id, content: editText)
                                }
                                showEditor = false
                            }
                        }
                    }
            }
        }
        .fileExporter(
            isPresented: $showExport,
            document: exportData.map { JSONFileDocument(data: $0) },
            contentType: .json,
            defaultFileName: "glasschat-diary.json"
        ) { _ in exportData = nil }
    }
}
