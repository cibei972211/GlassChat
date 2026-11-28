import Foundation
import Combine

/// 全局状态中枢：会话 / 记忆 / 日记 / 设置，全部本地加密持久化
@MainActor
final class ChatStore: ObservableObject {

    @Published var conversations: [Conversation] = []
    @Published var memories: [MemoryEntry] = []
    @Published var diaries: [DiaryEntry] = []
    @Published var settings: AppSettings = .standard

    @Published var typingConversationID: String?
    @Published var isGenerating = false

    private var timer: Timer?
    private var lastProactiveAt: Date = .distantPast

    // MARK: - 生命周期

    init() {
        settings = StorageService.shared.load(AppSettings.self, name: "settings") ?? .standard
        conversations = StorageService.shared.load([Conversation].self, name: "conversations") ?? []
        memories = StorageService.shared.load([MemoryEntry].self, name: "memories") ?? []
        diaries = StorageService.shared.load([DiaryEntry].self, name: "diaries") ?? []
        if conversations.isEmpty {
            conversations = [Conversation(name: "小树")]
        }
        startTimers()
    }

    private func startTimers() {
        timer?.invalidate()
        let t = Timer(timeInterval: 60, repeats: true) { [weak self] _ in
            guard let self else { return }
            Task { @MainActor in
                await self.minuteTick()
            }
        }
        RunLoop.main.add(t, forMode: .common)
        timer = t
        Task { await minuteTick() }
    }

    func onAppActive() {
        Task { await minuteTick() }
    }

    private func minuteTick() async {
        await diaryTick()
        await proactiveTick()
    }

    // MARK: - 持久化

    func persistSettings() { StorageService.shared.save(settings, name: "settings") }
    func persistConversations() { StorageService.shared.save(conversations, name: "conversations") }
    func persistMemories() { StorageService.shared.save(memories, name: "memories") }
    func persistDiaries() { StorageService.shared.save(diaries, name: "diaries") }

    func updateSettings(_ transform: (inout AppSettings) -> Void) {
        transform(&settings)
        persistSettings()
    }

    // MARK: - 会话管理

    func conversation(id: String) -> Conversation? {
        conversations.first { $0.id == id }
    }

    func createConversation(name: String) -> String {
        let conv = Conversation(name: name.isEmpty ? "新会话" : name)
        conversations.insert(conv, at: 0)
        persistConversations()
        return conv.id
    }

    func renameConversation(id: String, name: String) {
        guard let idx = conversations.firstIndex(where: { $0.id == id }) else { return }
        conversations[idx].name = name
        persistConversations()
    }

    func deleteConversation(id: String) {
        conversations.removeAll { $0.id == id }
        persistConversations()
    }

    func clearUnread(id: String) {
        guard let idx = conversations.firstIndex(where: { $0.id == id }) else { return }
        conversations[idx].unread = 0
        persistConversations()
    }

    // MARK: - 发送与回复

    func send(text: String, subject: String, conversationID: String) async {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty,
              let idx = conversations.firstIndex(where: { $0.id == conversationID }) else { return }
        conversations[idx].messages.append(ChatMessage(
            role: .user,
            content: trimmed,
            subject: subject.trimmingCharacters(in: .whitespacesAndNewlines)
        ))
        conversations[idx].updatedAt = Date()
        conversations[idx].unread = 0
        persistConversations()
        await generateReply(for: conversationID)
    }

    private func generateReply(for conversationID: String) async {
        guard let idx = conversations.firstIndex(where: { $0.id == conversationID }) else { return }
        isGenerating = true
        if settings.typingIndicator { typingConversationID = conversationID }
        defer {
            isGenerating = false
            typingConversationID = nil
        }

        do {
            let history = buildHistory(conversationID: conversationID)
            let system = buildSystemPrompt(conversationID: conversationID)

            var convo: [[String: Any]] = [["role": "system", "content": system]] + history
            var reply = ""

            switch settings.memoryMode {
            case .external:
                let result = try await APIService.chat(config: settings.api, messages: convo)
                reply = result.content

            case .tool:
                for _ in 0..<4 {
                    let result = try await APIService.chat(
                        config: settings.api,
                        messages: convo,
                        tools: MemoryToolSchemas.tools
                    )
                    if result.toolCalls.isEmpty {
                        reply = result.content
                        break
                    }
                    convo.append([
                        "role": "assistant",
                        "content": result.content,
                        "tool_calls": result.toolCalls.map {
                            ["id": $0.id, "type": "function",
                             "function": ["name": $0.name, "arguments": $0.arguments]]
                        }
                    ])
                    for call in result.toolCalls {
                        let output = MemoryService.execute(call, memories: &memories)
                        convo.append(["role": "tool", "tool_call_id": call.id, "content": output])
                    }
                    persistMemories()
                }
                if reply.isEmpty {
                    let result = try await APIService.chat(config: settings.api, messages: convo)
                    reply = result.content
                }
            }

            let cleaned = reply.trimmingCharacters(in: .whitespacesAndNewlines)
            if cleaned.isEmpty {
                await deliverSegments("（这次模型没返回内容，检查一下 API 配置？）", conversationID: conversationID)
            } else {
                await deliverSegments(cleaned, conversationID: conversationID)
            }

            if settings.memoryMode == .external {
                scheduleExtraction(conversationID: conversationID)
            }
        } catch {
            await deliverSegments("出错了：\(error.localizedDescription)", conversationID: conversationID)
        }
    }

    /// 仅以空行拆分，多段依次发送
    private func deliverSegments(_ reply: String, conversationID: String) async {
        var segments: [String]
        if settings.segmentedSend {
            segments = reply
                .components(separatedBy: "\n\n")
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty }
        } else {
            segments = [reply]
        }
        if segments.isEmpty { segments = [reply] }

        for (i, seg) in segments.enumerated() {
            if i > 0 && settings.segmentInterval > 0 {
                if settings.typingIndicator { typingConversationID = conversationID }
                try? await Task.sleep(nanoseconds: UInt64(settings.segmentInterval * 1_000_000_000))
            }
            guard let idx = conversations.firstIndex(where: { $0.id == conversationID }) else { return }
            conversations[idx].messages.append(ChatMessage(role: .assistant, content: seg))
            conversations[idx].updatedAt = Date()
        }

        if settings.readReceipt,
           let idx = conversations.firstIndex(where: { $0.id == conversationID }),
           let lastUserIdx = conversations[idx].messages.lastIndex(where: { $0.role == .user }) {
            conversations[idx].messages[lastUserIdx].readAt = Date()
        }
        persistConversations()
    }

    // MARK: - 上下文构建

    private func buildHistory(conversationID: String) -> [[String: Any]] {
        guard let conv = conversation(id: conversationID) else { return [] }
        return conv.messages
            .filter { $0.role != .system }
            .suffix(30)
            .map {
                [
                    "role": $0.role == .user ? "user" : "assistant",
                    "content": $0.subject.isEmpty ? $0.content : "（主题：\($0.subject)）\n\($0.content)"
                ]
            }
    }

    private func buildSystemPrompt(conversationID: String) -> String {
        var system = settings.activeTemplate.content

        if settings.memoryMode == .external {
            let conv = conversation(id: conversationID)
            let recentText = (conv?.messages.suffix(8) ?? []).map { $0.content }.joined(separator: "\n")
            let recalled = MemoryService.recall(
                memories: memories,
                context: recentText,
                count: settings.recallCount,
                days: settings.recallDays
            )
            if !recalled.isEmpty {
                system += "\n\n【关于用户的长期记忆】\n"
                system += recalled.map { "- \($0.content)" }.joined(separator: "\n")
            }
        }

        let recentDiaries = diaries.sorted { $0.day > $1.day }.prefix(5)
        if !recentDiaries.isEmpty {
            system += "\n\n【最近的日记（你的长期认知参考）】\n"
            system += recentDiaries.reversed()
                .map { "《\($0.day)》\($0.content)" }
                .joined(separator: "\n")
        }
        return system
    }

    // MARK: - 外置记忆模型：后台静默提取

    private func scheduleExtraction(conversationID: String) {
        guard let conv = conversation(id: conversationID) else { return }
        let snapshot = conv.messages.suffix(4)
            .map { "\($0.role == .user ? "用户" : "AI")：\($0.content)" }
            .joined(separator: "\n")
        let config = settings.effectiveMemoryAPI
        Task {
            let extracted = await MemoryService.extract(config: config, exchange: snapshot)
            guard !extracted.isEmpty else { return }
            for content in extracted where !self.memories.contains(where: { $0.content == content }) {
                self.memories.append(MemoryEntry(content: content, source: "自动提取"))
            }
            self.persistMemories()
        }
    }

    // MARK: - 自动日记（补生成前一天，后台静默）

    private func diaryTick() async {
        guard settings.diaryEnabled else { return }
        let cal = Calendar.current
        let today = cal.startOfDay(for: Date())

        for offset in 1...2 {
            guard let day = cal.date(byAdding: .day, value: -offset, to: today) else { continue }
            let dayStr = DayFormat.string(day)
            if diaries.contains(where: { $0.day == dayStr }) { continue }
            guard let nextDay = cal.date(byAdding: .day, value: 1, to: day) else { continue }

            let msgs = conversations
                .flatMap { $0.messages }
                .filter { $0.timestamp >= day && $0.timestamp < nextDay && $0.role != .system }
                .sorted { $0.timestamp < $1.timestamp }
            guard !msgs.isEmpty else { continue }

            let transcript = msgs
                .map { "\($0.role == .user ? "用户" : "AI")：\($0.content)" }
                .joined(separator: "\n")
            let truncated = transcript.count > 8000 ? String(transcript.prefix(8000)) : transcript

            if let content = await MemoryService.generateDiary(
                config: settings.api,
                style: settings.diaryStyle,
                transcript: truncated
            ) {
                let trimmed = content.trimmingCharacters(in: .whitespacesAndNewlines)
                if !trimmed.isEmpty {
                    diaries.append(DiaryEntry(day: dayStr, content: trimmed))
                    persistDiaries()
                }
            }
        }
    }

    // MARK: - AI 主动发消息

    private func proactiveTick() async {
        guard settings.proactiveEnabled, settings.proactiveIntervalMinutes > 0 else { return }
        let interval = Double(settings.proactiveIntervalMinutes) * 60
        guard Date().timeIntervalSince(lastProactiveAt) >= interval else { return }
        lastProactiveAt = Date()

        guard let conv = conversations.max(by: { $0.updatedAt < $1.updatedAt }) else { return }
        let recent = conv.messages.suffix(10)
            .map { "\($0.role == .user ? "用户" : "AI")：\($0.content)" }
            .joined(separator: "\n")
        let memoriesText = memories.suffix(10).map { "- \($0.content)" }.joined(separator: "\n")

        let (should, message) = await MemoryService.judgeProactive(
            config: settings.api,
            recent: recent,
            memoriesText: memoriesText
        )
        guard should,
              let idx = conversations.firstIndex(where: { $0.id == conv.id }) else { return }
        conversations[idx].messages.append(ChatMessage(role: .assistant, content: message))
        conversations[idx].updatedAt = Date()
        conversations[idx].unread += 1
        persistConversations()
    }

    // MARK: - 记忆 / 日记 管理

    func updateMemory(id: String, content: String) {
        guard let idx = memories.firstIndex(where: { $0.id == id }) else { return }
        memories[idx].content = content
        persistMemories()
    }

    func deleteMemory(id: String) {
        memories.removeAll { $0.id == id }
        persistMemories()
    }

    func updateDiary(id: String, content: String) {
        guard let idx = diaries.firstIndex(where: { $0.id == id }) else { return }
        diaries[idx].content = content
        persistDiaries()
    }

    func deleteDiary(id: String) {
        diaries.removeAll { $0.id == id }
        persistDiaries()
    }

    // MARK: - 导入导出

    func exportConversation(id: String) -> Data? {
        guard let conv = conversation(id: id) else { return nil }
        return try? JSONEncoder().encode([conv])
    }

    func exportAllConversations() -> Data? {
        try? JSONEncoder().encode(conversations)
    }

    func exportMemories() -> Data? {
        try? JSONEncoder().encode(memories)
    }

    /// 兼容 DeepSeek 官方导出 / 通用 OpenAI 格式 / 本应用导出格式
    func importJSON(_ data: Data) -> Int {
        guard let root = try? JSONSerialization.jsonObject(with: data) else { return 0 }

        var rawConvs: [[String: Any]] = []
        if let arr = root as? [[String: Any]] {
            rawConvs = arr
        } else if let dict = root as? [String: Any] {
            if let arr = dict["conversations"] as? [[String: Any]] {
                rawConvs = arr
            } else if let arr = dict["messages"] as? [[String: Any]] {
                rawConvs = [["title": "导入会话", "messages": arr]]
            } else if let arr = dict["data"] as? [[String: Any]] {
                rawConvs = arr
            }
        }
        guard !rawConvs.isEmpty else { return 0 }

        var imported = 0
        for raw in rawConvs {
            let title = (raw["title"] as? String)
                ?? (raw["name"] as? String)
                ?? (raw["id"] as? String)
                ?? "导入会话"
            guard let rawMsgs = (raw["messages"] as? [[String: Any]])
                    ?? (raw["history"] as? [[String: Any]])
                    ?? (raw["chat_messages"] as? [[String: Any]]) else { continue }

            var msgs: [ChatMessage] = []
            for m in rawMsgs {
                let roleRaw = ((m["role"] as? String) ?? (m["sender"] as? String) ?? "user").lowercased()
                guard let content = (m["content"] as? String)
                        ?? (m["text"] as? String)
                        ?? (m["message"] as? String),
                      !content.isEmpty else { continue }
                let role: MessageRole = ["user", "human", "me"].contains(roleRaw) ? .user : .assistant
                var msg = ChatMessage(role: role, content: content)
                if let ts = m["timestamp"] as? Double {
                    msg.timestamp = Date(timeIntervalSince1970: ts > 1e12 ? ts / 1000 : ts)
                } else if let ts = m["create_time"] as? Double {
                    msg.timestamp = Date(timeIntervalSince1970: ts > 1e12 ? ts / 1000 : ts)
                }
                msgs.append(msg)
            }
            guard !msgs.isEmpty else { continue }
            msgs.sort { $0.timestamp < $1.timestamp }
            conversations.insert(Conversation(name: title, messages: msgs), at: 0)
            imported += 1
        }
        if imported > 0 {
            persistConversations()
        }
        return imported
    }

    // MARK: - 备份与恢复

    func backup() -> Data? {
        let bundle = BackupBundle(
            settings: settings,
            conversations: conversations,
            memories: memories,
            diaries: diaries
        )
        return try? JSONEncoder().encode(bundle)
    }

    func restore(_ data: Data) -> Bool {
        guard let bundle = try? JSONDecoder().decode(BackupBundle.self, from: data) else { return false }
        if let s = bundle.settings {
            settings = s
            persistSettings()
        }
        conversations = bundle.conversations
        memories = bundle.memories
        diaries = bundle.diaries
        if conversations.isEmpty {
            conversations = [Conversation(name: "小树")]
        }
        persistConversations()
        persistMemories()
        persistDiaries()
        return true
    }
}
