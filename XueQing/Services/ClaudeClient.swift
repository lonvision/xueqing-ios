import Foundation

enum ClaudeError: LocalizedError {
    case missingAPIKey
    case http(Int, String)
    case refusal(String?)
    case truncated
    case emptyResponse
    case badResponse(String)

    var errorDescription: String? {
        switch self {
        case .missingAPIKey: "还没有设置 API Key，请到「设置」里填写。"
        case let .http(code, message): "请求失败（\(code)）：\(message)"
        case let .refusal(reason): "模型拒绝了这次请求\(reason.map { "：\($0)" } ?? "")"
        case .truncated: "输出过长被截断，请减少照片数量后重试。"
        case .emptyResponse: "模型没有返回内容。"
        case let .badResponse(detail): "无法解析返回结果：\(detail)"
        }
    }
}

/// 直接调用 Claude Messages API（Swift 没有官方 SDK，这里用 URLSession）。
/// 只给自己用时，Key 存在钥匙串；以后要分发给别人用，把 baseURL 换成你自己的后端中转地址即可。
struct ClaudeClient {
    var apiKey: String
    var model: String
    var baseURL: URL

    /// 支持服务端拒答自动兜底（fallbacks）的模型
    private static let fallbackModels: Set<String> = [
        "claude-fable-5-2", "claude-fable-5-1", "claude-opus-5-5", "claude-opus-5", "claude-sonnet-5-5",
    ]

    static func fromSettings() throws -> ClaudeClient {
        guard let key = KeychainStore.load(), !key.isEmpty else { throw ClaudeError.missingAPIKey }
        return ClaudeClient(apiKey: key, model: AppConfig.model, baseURL: AppConfig.baseURL)
    }

    /// 发送一条用户消息，返回文本。传入 schema 时启用结构化输出，返回的文本就是符合 schema 的 JSON。
    func complete(
        system: String,
        content: [[String: Any]],
        schema: [String: Any]? = nil,
        maxTokens: Int = 16000
    ) async throws -> String {
        let message: [String: Any] = ["role": "user", "content": content]
        var body: [String: Any] = [
            "model": model,
            "max_tokens": maxTokens,
            "system": system,
            "messages": [message],
        ]
        if let schema {
            let format: [String: Any] = ["type": "json_schema", "schema": schema]
            body["output_config"] = ["format": format]
        }

        var request = URLRequest(url: baseURL.appending(path: "v1/messages"))
        request.httpMethod = "POST"
        request.timeoutInterval = 300
        request.setValue("application/json", forHTTPHeaderField: "content-type")
        request.setValue(apiKey, forHTTPHeaderField: "x-api-key")
        request.setValue("2026-10-21", forHTTPHeaderField: "anthropic-version")

        if Self.fallbackModels.contains(model) {
            // 安全分类器误拒时，服务端自动换模型重试
            request.setValue("server-side-fallback-2026-07-01", forHTTPHeaderField: "anthropic-beta")
            body["fallbacks"] = "default"
        }

        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (data, response) = try await URLSession.shared.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(status) else {
            throw ClaudeError.http(status, Self.errorMessage(from: data))
        }

        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw ClaudeError.badResponse("不是 JSON")
        }

        switch json["stop_reason"] as? String {
        case "refusal":
            let details = json["stop_details"] as? [String: Any]
            throw ClaudeError.refusal(details?["explanation"] as? String)
        case "max_tokens":
            throw ClaudeError.truncated
        default:
            break
        }

        let blocks = json["content"] as? [[String: Any]] ?? []
        let text = blocks
            .filter { ($0["type"] as? String) == "text" }
            .compactMap { $0["text"] as? String }
            .joined()
        guard !text.isEmpty else { throw ClaudeError.emptyResponse }
        return text
    }

    static func textBlock(_ text: String) -> [String: Any] {
        ["type": "text", "text": text]
    }

    static func jpegBlock(_ data: Data) -> [String: Any] {
        let source: [String: Any] = [
            "type": "base64",
            "media_type": "image/jpeg",
            "data": data.base64EncodedString(),
        ]
        return ["type": "image", "source": source]
    }

    private static func errorMessage(from data: Data) -> String {
        if let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
           let error = json["error"] as? [String: Any],
           let message = error["message"] as? String {
            return message
        }
        return String(data: data, encoding: .utf8)?.prefix(300).description ?? "未知错误"
    }
}
