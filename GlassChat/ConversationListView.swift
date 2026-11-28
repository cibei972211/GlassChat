import SwiftUI

/// 会话列表页：顶部玻璃导航栏（编辑 / 信息 / 设置）+ 会话条目 + 底部搜索与新建
struct ConversationListView: View {
    @EnvironmentObject var store: ChatStore

    @State var path = NavigationPath()
    @State var search = ""
    @State var editMode = false
    @State var showSettings = false
    @State var showNewChatAlert = false
    @State var newChatName = ""

    var body: some View {
        NavigationStack(path: $path) {
            VStack(spacing: 0) {
                topBar

                List {
                    ForEach(filteredConversations) { conv in
                        Button {
                            path.append(conv.id)
                        } label: {
                            rowLabel(conv)
                        }
                        .buttonStyle(.plain)
                        .listRowBackground(Color.clear)
                        .listRowSeparator(.hidden)
                        .listRowInsets(EdgeInsets(top: 4, leading: 12, bottom: 4, trailing: 12))
                        .swipeActions(edge: .trailing) {
                            Button(role: .destructive) {
                                store.deleteConversation(id: conv.id)
                            } label: {
                                Label("删除", systemImage: "trash")
                            }
                        }
                    }
                }
                .listStyle(.plain)
                .scrollContentBackground(.hidden)

                bottomBar
            }
            .navigationDestination(for: String.self) { id in
                ChatDetailView(conversationID: id)
            }
            .toolbar(.hidden, for: .navigationBar)
        }
        .sheet(isPresented: $showSettings) {
            SettingsView()
        }
        .alert("新建会话", isPresented: $showNewChatAlert) {
            TextField("会话名称", text: $newChatName)
            Button("创建") {
                let id = store.createConversation(name: newChatName)
                newChatName = ""
                path.append(id)
            }
            Button("取消", role: .cancel) { newChatName = "" }
        }
    }

    private var filteredConversations: [Conversation] {
        let key = search.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !key.isEmpty else { return store.conversations }
        return store.conversations.filter { conv in
            conv.name.localizedCaseInsensitiveContains(key)
                || conv.messages.contains { $0.content.localizedCaseInsensitiveContains(key) }
        }
    }

    // MARK: 顶部栏

    private var topBar: some View {
        GlassPanel(cornerRadius: 0, padding: 12) {
            HStack {
                Button(editMode ? "完成" : "编辑") {
                    withAnimation { editMode.toggle() }
                }
                .font(.body)

                Spacer()

                Text("信息")
                    .font(.headline)

                Spacer()

                Button {
                    showSettings = true
                } label: {
                    Image(systemName: "gearshape")
                        .font(.system(size: 19))
                }
            }
            .foregroundStyle(.blue)
        }
    }

    // MARK: 会话行

    private func rowLabel(_ conv: Conversation) -> some View {
        HStack(spacing: 12) {
            if editMode {
                Button {
                    store.deleteConversation(id: conv.id)
                } label: {
                    Image(systemName: "minus.circle.fill")
                        .foregroundStyle(.red)
                }
                .buttonStyle(.plain)
            }

            ZStack {
                Circle()
                    .fill(Color(hex: store.settings.myBubbleHex).opacity(0.28))
                    .frame(width: 48, height: 48)
                Text(String(conv.name.prefix(1)))
                    .font(.title3.bold())
                    .foregroundStyle(Color(hex: store.settings.myBubbleHex))
            }

            VStack(alignment: .leading, spacing: 3) {
                HStack {
                    Text(conv.name)
                        .font(.body.weight(.medium))
                        .foregroundStyle(.primary)
                    if conv.isUnknown {
                        Text("陌生号码")
                            .font(.caption2)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1)
                            .background(Color.primary.opacity(0.12))
                            .clipShape(Capsule())
                    }
                    Spacer()
                    Text(conv.updatedAt.formatted(date: .abbreviated, time: .shortened))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Text(conv.messages.last?.content.replacingOccurrences(of: "\n", with: " ") ?? "还没有消息")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }

            if conv.unread > 0 {
                Circle()
                    .fill(Color.blue)
                    .frame(width: 10, height: 10)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(
            GlassPanel(cornerRadius: 18, padding: 0) { Color.clear }
        )
        .contentShape(Rectangle())
    }

    // MARK: 底部栏

    private var bottomBar: some View {
        GlassPanel(cornerRadius: 0, padding: 10) {
            HStack(spacing: 10) {
                HStack(spacing: 6) {
                    Image(systemName: "magnifyingglass")
                        .foregroundStyle(.secondary)
                    TextField("搜索", text: $search)
                        .font(.body)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 8)
                .background(Color.primary.opacity(0.08))
                .clipShape(Capsule())

                Button {
                    showNewChatAlert = true
                } label: {
                    Image(systemName: "square.and.pencil")
                        .font(.system(size: 20))
                        .foregroundStyle(.blue)
                        .frame(width: 38, height: 38)
                }
            }
        }
    }
}
