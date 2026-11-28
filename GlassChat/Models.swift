import Foundation

// MARK: - 数据模型

struct ChatMessage: Identifiable, Codable, Equatable {
    var id: String = UUID().uuidString
    var role: MessageRole
    var content: String
    var subject: String = ""
    var timestamp: Date = Date()
    var readAt: Date? = nil
}

enum MessageRole: String, Codable, Equatable {
    case user, assistant, system
}

struct Conversation: Identifiable, Codable, Equatable {
    var id: String = UUID().uuidString
    var name: String
    var isUnknown: Bool = false
    var messages: [ChatMessage] = []
    var unread: Int = 0
    var createdAt: Date = Date()
    var updatedAt: Date = Date()
}

struct MemoryEntry: Identifiable, Codable, Equatable {
    var id: String = UUID().uuidString
    var content: String
    var source: String = ""
    var createdAt: Date = Date()
}

struct DiaryEntry: Identifiable, Codable, Equatable {
    var id: String = UUID().uuidString
    var day: String
    var content: String
}

struct PersonaTemplate: Identifiable, Codable, Equatable {
    var id: String = UUID().uuidString
    var name: String
    var content: String
}

// MARK: - 设置

struct APIConfig: Codable, Equatable {
    var baseURL: String = "https://api.deepseek.com/v1"
    var apiKey: String = ""
    var modelName: String = "deepseek-chat"
    var maxTokens: Int = 2048
}

enum MemoryMode: String, Codable, CaseIterable, Identifiable {
    case external, tool
    var id: String { rawValue }
    var label: String {
        switch self {
        case .external: return "外置独立记忆模型"
        case .tool: return "主模型工具调用记忆"
        }
    }
}

enum BackgroundKind: String, Codable, CaseIterable, Identifiable {
    case color, image
    var id: String { rawValue }
    var label: String { self == .color ? "纯色背景" : "本地图片" }
}

struct AppSettings: Codable, Equatable {
    // 基础设置
    var templates: [PersonaTemplate]
    var activeTemplateID: String
    var segmentedSend: Bool = true
    var segmentInterval: Double = 1.5
    var enterSends: Bool = true
    var proactiveEnabled: Bool = false
    var proactiveIntervalMinutes: Int = 60
    var readReceipt: Bool = true
    var typingIndicator: Bool = true

    // 进阶设置
    var memoryMode: MemoryMode = .external
    var shareAPI: Bool = true
    var api: APIConfig = APIConfig()
    var memoryAPI: APIConfig = APIConfig()
    var recallCount: Int = 6
    var recallDays: Int = 30
    var diaryEnabled: Bool = true
    var diaryStyle: String = "用第一人称写日记，温暖、真实、有细节，150字以内。"

    // 外观设置
    var backgroundKind: BackgroundKind = .color
    var backgroundColorHex: String = "#0B1020"
    var backgroundImageData: Data? = nil
    var glassBlur: Double = 18
    var glassOpacity: Double = 0.5
    var glassHighlight: Double = 0.5
    var glassFeather: Double = 0.5
    var frostedBubbles: Bool = false
    var myBubbleHex: String = "#0A84FF"
    var theirBubbleHex: String = "#3A3A3C"
    var darkMode: Bool = true

    static var standard: AppSettings {
        let t = PersonaTemplate(
            name: "默认人设",
            content: "你是小树，一个温柔、活泼、有点小傲娇的AI朋友。说话自然口语化，会用语气词，关心用户的生活，记得用户说过的事。回复不要过度正式，像朋友聊天一样。"
        )
        return AppSettings(templates: [t], activeTemplateID: t.id)
    }

    var activeTemplate: PersonaTemplate {
        templates.first { $0.id == activeTemplateID }
            ?? templates.first
            ?? PersonaTemplate(name: "默认", content: "你是一个友好的AI助手。")
    }

    var effectiveMemoryAPI: APIConfig { shareAPI ? api : memoryAPI }
}

// MARK: - 备份

struct BackupBundle: Codable {
    var version: Int = 1
    var settings: AppSettings?
    var conversations: [Conversation]
    var memories: [MemoryEntry]
    var diaries: [DiaryEntry]
}

// MARK: - 工具

enum DayFormat {
    static let formatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd"
        f.locale = Locale(identifier: "en_US_POSIX")
        return f
    }()

    static func string(_ date: Date) -> String {
        formatter.string(from: date)
    }
}

enum JSONHelper {
    /// 从模型输出里抠出第一个 JSON 对象/数组
    static func extract(_ text: String) -> String {
        var s = text
        if let r = s.range(of: "```json") { s = String(s[r.upperBound...]) }
        if let r = s.range(of: "```") { s = String(s[..<r.lowerBound]) }
        return s.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func parseObject(_ text: String) -> [String: Any]? {
        let s = extract(text)
        guard let data = s.data(using: .utf8),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            // 兜底：截取第一个 { 到最后一个 }
            guard let a = s.firstIndex(of: "{"), let b = s.lastIndex(of: "}"), a < b else { return nil }
            let sub = String(s[a...b])
            guard let data = sub.data(using: .utf8),
                  let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
            return obj
        }
        return obj
    }

    static func parseList(_ text: String) -> [String] {
        let s = extract(text)
        guard let a = s.firstIndex(of: "["), let b = s.lastIndex(of: "]"), a < b else { return [] }
        let sub = String(s[a...b])
        guard let data = sub.data(using: .utf8),
              let arr = try? JSONSerialization.jsonObject(with: data) as? [Any] else { return [] }
        var out: [String] = []
        for item in arr {
            if let str = item as? String {
                out.append(str)
            } else if let dict = item as? [String: Any] {
                for key in ["content", "memory", "text", "fact"] {
                    if let v = dict[key] as? String, !v.isEmpty {
                        out.append(v)
                        break
                    }
                }
            }
        }
        return out.filter { !$0.isEmpty }
    }

    static func escape(_ s: String) -> String {
        s.replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")
            .replacingOccurrences(of: "\n", with: "\\n")
    }
}
