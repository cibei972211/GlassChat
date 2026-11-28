import Foundation

// MARK: - 双模式长期记忆 + 自动日记 + AI 主动消息

/// 工具调用模式下的记忆工具定义
enum MemoryToolSchemas {
    static let tools: [[String: Any]] = [
        [
            "type": "function",
            "function": [
                "name": "save_memory",
                "description": "保存一条关于用户的长期记忆（偏好、习惯、重要事件、身份信息等）",
                "parameters": [
                    "type": "object",
                    "properties": [
                        "content": ["type": "string", "description": "记忆内容，一句话说清"]
                    ],
                    "required": ["content"]
                ]
            ]
        ],
        [
            "type": "function",
            "function": [
                "name": "search_memory",
                "description": "按关键词搜索长期记忆",
                "parameters": [
                    "type": "object",
                    "properties": [
                        "query": ["type": "string", "description": "搜索关键词"]
                    ],
                    "required": ["query"]
                ]
            ]
        ],
        [
            "type": "function",
            "function": [
                "name": "update_memory",
                "description": "更新一条长期记忆的内容",
                "parameters": [
                    "type": "object",
                    "properties": [
                        "id": ["type": "string", "description": "记忆ID"],
                        "content": ["type": "string", "description": "新的记忆内容"]
                    ],
                    "required": ["id", "content"]
                ]
            ]
        ],
        [
            "type": "function",
            "function": [
                "name": "delete_memory",
                "description": "删除一条长期记忆",
                "parameters": [
                    "type": "object",
                    "properties": [
                        "id": ["type": "string", "description": "记忆ID"]
                    ],
                    "required": ["id"]
                ]
            ]
        ]
    ]
}

enum MemoryService {

    // MARK: 模式一：外置独立记忆模型 —— 信息提取

    static let extractSystem = """
    你是长期记忆提取器。从用户和AI的对话里提取值得长期记住的信息（用户的身份、偏好、习惯、目标、重要经历、重要日期等）。
    输出要求：只输出一个JSON数组，每个元素是 {"content": "一条记忆"}。最多5条，没有值得记的就输出 []。不要输出任何其他文字。
    """

    static func extract(config: APIConfig, exchange: String) async -> [String] {
        guard !config.modelName.isEmpty else { return [] }
        guard let reply = try? await APIService.ask(config: config, system: extractSystem, user: exchange) else {
            return []
        }
        return JSONHelper.parseList(reply)
    }

    // MARK: 召回：关键词重叠 + 时间衰减（本地计算，不占模型token）

    static func recall(
        memories: [MemoryEntry],
        context: String,
        count: Int,
        days: Int
    ) -> [MemoryEntry] {
        let cutoff = Date().addingTimeInterval(-Double(days) * 86400)
        let candidates = memories.filter { $0.createdAt >= cutoff }
        let queryTokens = tokenize(context)

        let scored = candidates.map { entry -> (MemoryEntry, Double) in
            let entryTokens = tokenize(entry.content)
            var overlap = 0
            for t in entryTokens where queryTokens.contains(t) {
                overlap += 1
            }
            let ageDays = Date().timeIntervalSince(entry.createdAt) / 86400
            let recency = max(0, 3 - ageDays * 0.05)
            return (entry, Double(overlap) * 2 + recency)
        }
        return scored
            .sorted { $0.1 > $1.1 }
            .prefix(max(0, count))
            .map { $0.0 }
    }

    /// 中文按二元组切词 + 英文按单词切词
    static func tokenize(_ text: String) -> Set<String> {
        var tokens = Set<String>()
        for word in text.split(whereSeparator: { !$0.isLetter && !$0.isNumber }) {
            let s = String(word)
            if s.count == 1 {
                continue
            }
            if s.contains(where: { !$0.isASCII }), s.count <= 6 {
                let chars = Array(s)
                if chars.count >= 2 {
                    for i in 0..<(chars.count - 1) {
                        tokens.insert(String(chars[i...i + 1]))
                    }
                }
            } else if s.count >= 2 {
                tokens.insert(s.lowercased())
            }
        }
        return tokens
    }

    // MARK: 模式二：主模型工具调用 —— 工具执行

    static func execute(_ call: ToolCall, memories: inout [MemoryEntry]) -> String {
        let args = (try? JSONSerialization.jsonObject(with: Data(call.arguments.utf8))) as? [String: Any] ?? [:]
        switch call.name {
        case "save_memory":
            guard let content = args["content"] as? String, !content.isEmpty else {
                return "{\"ok\": false, \"error\": \"content 不能为空\"}"
            }
            let entry = MemoryEntry(content: content, source: "AI写入")
            memories.append(entry)
            return "{\"ok\": true, \"id\": \"\(entry.id)\"}"
        case "search_memory":
            let query = (args["query"] as? String ?? "").lowercased()
            let hits = memories.filter { $0.content.lowercased().contains(query) }.prefix(5)
            let items = hits.map { "{\"id\": \"\($0.id)\", \"content\": \"\(JSONHelper.escape($0.content))\"}" }
            return "{\"results\": [\(items.joined(separator: ","))]}"
        case "update_memory":
            if let id = args["id"] as? String,
               let content = args["content"] as? String,
               let idx = memories.firstIndex(where: { $0.id == id }) {
                memories[idx].content = content
                return "{\"ok\": true}"
            }
            return "{\"ok\": false, \"error\": \"没找到这条记忆\"}"
        case "delete_memory":
            if let id = args["id"] as? String {
                memories.removeAll { $0.id == id }
                return "{\"ok\": true}"
            }
            return "{\"ok\": false, \"error\": \"id 不能为空\"}"
        default:
            return "{\"ok\": false, \"error\": \"未知工具\"}"
        }
    }

    // MARK: 自动日记

    static let diarySystemBase = "你是日记生成器。根据给定的聊天记录写一篇日记。"

    static func generateDiary(config: APIConfig, style: String, transcript: String) async -> String? {
        let system = diarySystemBase + "\n风格要求：" + style
        let user = "以下是今天的聊天记录：\n\n\(transcript)\n\n请写今天的日记。"
        return try? await APIService.ask(config: config, system: system, user: user)
    }

    // MARK: AI 主动消息判断

    static let proactiveSystem = """
    你是一个聊天软件里的AI角色。根据最近的聊天记录和你对用户的记忆，判断现在是否值得主动给用户发一条消息。
    无聊、打扰、没话找话的时候不要发。只在确实有值得说的事（关心、提醒、想起某件事、有趣的想法）时才发。
    只输出一个JSON对象：{"should": true, "message": "消息内容"} 或 {"should": false}。不要输出其他文字。
    """

    static func judgeProactive(config: APIConfig, recent: String, memoriesText: String) async -> (Bool, String) {
        let user = "【记忆】\n\(memoriesText)\n\n【最近聊天】\n\(recent)"
        guard let reply = try? await APIService.ask(config: config, system: proactiveSystem, user: user),
              let obj = JSONHelper.parseObject(reply) else {
            return (false, "")
        }
        let should = (obj["should"] as? Bool) ?? false
        let message = (obj["message"] as? String) ?? ""
        return (should && !message.isEmpty, message)
    }
}
