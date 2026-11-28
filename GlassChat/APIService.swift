import Foundation

// MARK: - OpenAI 兼容接口封装（DeepSeek / 本地模型 / 任意中转都通用）

struct ToolCall: Identifiable, Equatable {
    let id: String
    let name: String
    let arguments: String
}

struct ChatCompletionResult {
    var content: String
    var toolCalls: [ToolCall]
}

enum APIError: LocalizedError {
    case badURL
    case http(Int, String)
    case decode

    var errorDescription: String? {
        switch self {
        case .badURL: return "接口地址格式不对，检查一下 baseURL"
        case .http(let code, let body): return "接口返回 \(code)：\(body)"
        case .decode: return "接口返回内容解析失败"
        }
    }
}

enum APIService {

    /// messages / tools 用 [String: Any]，兼容各家扩展字段
    static func chat(
        config: APIConfig,
        messages: [[String: Any]],
        tools: [[String: Any]]? = nil
    ) async throws -> ChatCompletionResult {
        var base = config.baseURL.trimmingCharacters(in: .whitespacesAndNewlines)
        while base.hasSuffix("/") { base.removeLast() }
        let urlString = base.hasSuffix("/chat/completions") ? base : base + "/chat/completions"
        guard let url = URL(string: urlString) else { throw APIError.badURL }

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = 120
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if !config.apiKey.isEmpty {
            request.setValue("Bearer \(config.apiKey)", forHTTPHeaderField: "Authorization")
        }

        var body: [String: Any] = [
            "model": config.modelName,
            "messages": messages,
            "max_tokens": config.maxTokens,
            "temperature": 0.8
        ]
        if let tools, !tools.isEmpty {
            body["tools"] = tools
            body["tool_choice"] = "auto"
        }
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (data, response) = try await URLSession.shared.data(for: request)
        if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
            let text = String(data: data.prefix(400), encoding: .utf8) ?? ""
            throw APIError.http(http.statusCode, text)
        }

        guard
            let root = try JSONSerialization.jsonObject(with: data) as? [String: Any],
            let choices = root["choices"] as? [[String: Any]],
            let first = choices.first,
            let message = first["message"] as? [String: Any]
        else {
            throw APIError.decode
        }

        let content = message["content"] as? String ?? ""
        var calls: [ToolCall] = []
        if let rawCalls = message["tool_calls"] as? [[String: Any]] {
            for raw in rawCalls {
                let id = raw["id"] as? String ?? UUID().uuidString
                if let fn = raw["function"] as? [String: Any] {
                    calls.append(ToolCall(
                        id: id,
                        name: fn["name"] as? String ?? "",
                        arguments: fn["arguments"] as? String ?? "{}"
                    ))
                }
            }
        }
        return ChatCompletionResult(content: content, toolCalls: calls)
    }

    /// 简单的单轮问答（记忆提取 / 日记 / 主动判断都用它）
    static func ask(config: APIConfig, system: String, user: String) async throws -> String {
        let result = try await chat(config: config, messages: [
            ["role": "system", "content": system],
            ["role": "user", "content": user]
        ])
        return result.content
    }
}
