import SwiftUI

/// 聊天详情页：玻璃顶栏（返回+未读角标 / 头像昵称 / 视频）+ 消息区 + 输入栏
struct ChatDetailView: View {
    @EnvironmentObject var store: ChatStore
    let conversationID: String

    @Environment(\.dismiss) private var dismiss

    @State var showExport = false
    @State var exportData: Data?
    @State var showClearConfirm = false
    @State var showRenameAlert = false
    @State var renameText = ""
    @State var showVideoAlert = false

    private var conv: Conversation? {
        store.conversation(id: conversationID)
    }

    var body: some View {
        VStack(spacing: 0) {
            topBar
            messageList
            ChatInputBar(
                conversationID: conversationID,
                onExport: doExport,
                onClear: { showClearConfirm = true },
                onRename: {
                    renameText = conv?.name ?? ""
                    showRenameAlert = true
                }
            )
        }
        .toolbar(.hidden, for: .navigationBar)
        .gesture(edgeSwipe)
        .onAppear { store.clearUnread(id: conversationID) }
        .alert("视频通话不可用", isPresented: $showVideoAlert) {
            Button("知道了", role: .cancel) {}
        } message: {
            Text("这是本地 AI 聊天，没有真实的通话对象，视频按钮只保留了 iMessage 的界面形态。")
        }
        .alert("清空聊天记录", isPresented: $showClearConfirm) {
            Button("清空", role: .destructive) { clearChat() }
            Button("取消", role: .cancel) {}
        } message: {
            Text("确定要把这个会话的全部消息删掉吗？此操作不可恢复。")
        }
        .alert("重命名会话", isPresented: $showRenameAlert) {
            TextField("会话名称", text: $renameText)
            Button("保存") {
                store.renameConversation(id: conversationID, name: renameText)
            }
            Button("取消", role: .cancel) {}
        }
        .fileExporter(
            isPresented: $showExport,
            document: exportData.map { JSONFileDocument(data: $0) },
            contentType: .json,
            defaultFilename: "\(conv?.name ?? "会话").json"
        ) { _ in
            exportData = nil
        }
    }

    // MARK: 顶栏

    private var topBar: some View {
        GlassPanel(cornerRadius: 0, padding: 10) {
            HStack(spacing: 8) {
                Button {
                    dismiss()
                } label: {
                    HStack(spacing: 3) {
                        Image(systemName: "chevron.left")
                            .font(.system(size: 20, weight: .semibold))
                        if let u = conv?.unread, u > 0 {
                            Text("\(u)")
                                .font(.caption2.bold())
                                .padding(.horizontal, 5)
                                .padding(.vertical, 1)
                                .background(Circle().fill(Color.blue))
                        }
                    }
                    .foregroundStyle(.blue)
                }

                Spacer()

                Button {
                    showRenameAlert = true
                    renameText = conv?.name ?? ""
                } label: {
                    HStack(spacing: 5) {
                        ZStack {
                            Circle()
                                .fill(Color(hex: store.settings.myBubbleHex).opacity(0.28))
                                .frame(width: 32, height: 32)
                            Text(String((conv?.name ?? "?").prefix(1)))
                                .font(.caption.bold())
                                .foregroundStyle(Color(hex: store.settings.myBubbleHex))
                        }
                        Text(conv?.name ?? "")
                            .font(.body.weight(.medium))
                            .foregroundStyle(.primary)
                        Image(systemName: "chevron.right")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                }

                Spacer()

                Button {
                    showVideoAlert = true
                } label: {
                    Image(systemName: "video")
                        .font(.system(size: 19))
                        .foregroundStyle(.blue)
                }
            }
        }
    }

    // MARK: 消息区

    private var messageList: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 10) {
                    if let conv {
                        let lastUserIndex = conv.messages.lastIndex(where: { $0.role == .user })
                        ForEach(Array(conv.messages.enumerated()), id: \.element.id) { index, msg in
                            MessageBubbleView(
                                message: msg,
                                isRight: msg.role == .user,
                                isLastUser: index == lastUserIndex
                            )
                            .id(msg.id)
                        }
                    }
                    if store.typingConversationID == conversationID {
                        HStack {
                            TypingIndicatorView()
                            Spacer(minLength: 64)
                        }
                        .padding(.horizontal, 12)
                    }
                    Color.clear.frame(height: 1)
                }
                .padding(.vertical, 12)
            }
            .scrollDismissesKeyboard(.interactively)
            .onChange(of: conv?.messages.count) { _, _ in
                if let last = conv?.messages.last {
                    withAnimation { proxy.scrollTo(last.id, anchor: .bottom) }
                }
            }
            .onAppear {
                if let last = conv?.messages.last {
                    proxy.scrollTo(last.id, anchor: .bottom)
                }
            }
        }
    }

    // MARK: 交互

    private var edgeSwipe: some Gesture {
        DragGesture(minimumDistance: 20)
            .onEnded { value in
                if value.startLocation.x < 40 && value.translation.width > 80 {
                    dismiss()
                }
            }
    }

    private func doExport() {
        exportData = store.exportConversation(id: conversationID)
        if exportData != nil {
            showExport = true
        }
    }

    private func clearChat() {
        guard let idx = store.conversations.firstIndex(where: { $0.id == conversationID }) else { return }
        store.conversations[idx].messages = []
        store.conversations[idx].updatedAt = Date()
        store.persistConversations()
    }
}
