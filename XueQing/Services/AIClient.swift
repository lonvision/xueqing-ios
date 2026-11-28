import Foundation

enum AIError: LocalizedError {
    case noProvider
    case missingAPIKey(String)
    case missingModel(String)
    case badURL(String)
    case visionUnsupported(String)
    case http(Int, String)
    case refusal(String?)
    case truncated
    case emptyResponse
    case badResponse(String)
    case network(String, URLError)

    var errorDescription: String? {
        switch self {
        case .noProvider: "还没有配置 AI 服务，请到「设置 → 管理 AI 服务」添加。"
        case let .missingAPIKey(name): "「\(name)」还没有填写 API Key。"
        case let .missingModel(name): "「\(name)」还没有填写模型名称。"
        case let .badURL(url): "API 地址无效：\(url)"
        case let .visionUnsupported(name): "「\(name)」被标记为不支持图片，不能用来批改作业。请在设置里换一个支持图片的服务。"
        case let .http(code, message): "请求失败（\(code)）：\(message)"
        case let .refusal(reason): "模型拒绝了这次请求\(reason.map { "：\($0)" } ?? "")"
        case .truncated: "输出过长被截断，请减少照片数量后重试。"
        case .emptyResponse: "模型没有返回内容。"
        case let .badResponse(detail): "无法解析返回结果：\(detail)"
        case let .network(url, error): Self.networkMessage(url: url, error: error)
        }
    }

    private static func networkMessage(url: String, error: URLError) -> String {
        let finalURL = error.failingURL?.absoluteString ?? url
        let redirected = finalURL != url ? "\n实际访问：\(finalURL)（发生了跳转）" : ""
        let reason: String
        switch error.code {
        case .appTransportSecurityRequiresSecureConnection:
            reason = Bundle.main.allowsHTTP
                ? "系统拦截了 http 请求。请把错误截图发给开发者。"
                : "当前安装的版本不允许 http。请安装最新版本（设置 → 关于 →「http 访问」应显示「已允许」）。"
        case .cannotConnectToHost, .cannotFindHost:
            reason = "连不上服务器。请检查地址和端口，手机和服务器是否在同一网络，以及是否允许了「本地网络」权限。"
        case .timedOut:
            reason = "请求超时。服务器响应太慢或网络不通。"
        case .notConnectedToInternet:
            reason = "手机没有联网。"
        case .secureConnectionFailed, .serverCertificateUntrusted, .serverCertificateHasBadDate,
             .serverCertificateNotYetValid, .serverCertificateHasUnknownRoot:
            reason = "https 证书或加密连接有问题。自签证书的服务请改用 http 地址。"
        default:
            reason = error.localizedDescription
        }
        return "\(reason)\n请求地址：\(url)\(redirected)\n（错误码 \(error.code.rawValue)）"
    }
}

/// 统一的 AI 调用入口。
/// - Claude：原生 Messages API，支持结构化输出。
/// - 其他平台：OpenAI 兼容的 Chat Completions 接口（通义千问、豆包、DeepSeek、Kimi、智谱、OpenAI、Gemini 等）。
struct AIClient {
    let provider: AIProvider
    let apiKey: String

    var displayName: String { "\(provider.name) · \(provider.model)" }

    static func make(for role: AIRole) throws -> AIClient {
        guard let provider = ProviderStore.shared.provider(for: role) else { throw AIError.noProvider }
        return try make(provider: provider, apiKey: provider.apiKey ?? "")
    }

    static func make(provider: AIProvider, apiKey: String) throws -> AIClient {
        guard !apiKey.trimmed.isEmpty else { throw AIError.missingAPIKey(provider.name) }
        guard !provider.model.trimmed.isEmpty else { throw AIError.missingModel(provider.name) }
        return AIClient(provider: provider, apiKey: apiKey.trimmed)
    }

    /// 发送一次请求，返回文本。传入 schema 时要求模型输出符合 schema 的 JSON。
    func complete(
        system: String,
        text: String,
        images: [Data] = [],
        schema: [String: Any]? = nil,
        maxTokens: Int = 16000
    ) async throws -> String {
        if !images.isEmpty && !provider.supportsVision {
            throw AIError.visionUnsupported(provider.name)
        }

        let request: URLRequest
        switch provider.kind {
        case .anthropic:
            request = try anthropicRequest(system: system, text: text, images: images, schema: schema, maxTokens: maxTokens)
        case .openAICompatible:
            request = try openAIRequest(system: system, text: text, images: images, schema: schema)
        }

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await URLSession.shared.data(for: request)
        } catch let error as URLError {
            throw AIError.network(request.url?.absoluteString ?? "", error)
        }
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(status) else {
            throw AIError.http(status, Self.errorMessage(from: data))
        }
        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw AIError.badResponse("不是 JSON")
        }

        switch provider.kind {
        case .anthropic: return try Self.parseAnthropic(json)
        case .openAICompatible: return try Self.parseOpenAI(json)
        }
    }

    /// 从模型输出中取出 JSON 对象并解码（兼容 ```json 代码块、前后多余文字）
    static func decodeJSON<T: Decodable>(_ type: T.Type, from text: String) throws -> T {
        var s = text.trimmed
        if let start = s.firstIndex(of: "{"), let end = s.lastIndex(of: "}"), start < end {
            s = String(s[start...end])
        }
        do {
            return try JSONDecoder().decode(T.self, from: Data(s.utf8))
        } catch {
            throw AIError.badResponse("返回的内容不是需要的 JSON 格式。可在 AI 服务设置里换一种「JSON 输出方式」或换模型。")
        }
    }

    // MARK: - 通用

    private func endpoint(_ path: String) throws -> URL {
        let raw = provider.baseURL.trimmed
        guard let base = URL(string: raw), let scheme = base.scheme, scheme.hasPrefix("http") else {
            throw AIError.badURL(raw)
        }
        return base.appending(path: path)
    }

    private static func schemaString(_ schema: [String: Any]) -> String {
        guard let data = try? JSONSerialization.data(withJSONObject: schema, options: [.prettyPrinted, .sortedKeys]) else { return "{}" }
        return String(data: data, encoding: .utf8) ?? "{}"
    }

    private static func errorMessage(from data: Data) -> String {
        if let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
            if let error = json["error"] as? [String: Any], let message = error["message"] as? String {
                return message
            }
            if let message = json["error"] as? String { return message }
            if let message = json["message"] as? String { return message }
        }
        return String(data: data, encoding: .utf8)?.prefix(300).description ?? "未知错误"
    }

    // MARK: - Anthropic（Claude）

    /// 支持服务端拒答自动兜底（fallbacks）的模型
    private static let fallbackModels: Set<String> = [
        "claude-fable-5-2", "claude-fable-5-1", "claude-opus-5-5", "claude-opus-5", "claude-sonnet-5-5",
    ]

    private func anthropicRequest(
        system: String, text: String, images: [Data], schema: [String: Any]?, maxTokens: Int
    ) throws -> URLRequest {
        var content: [[String: Any]] = []
        for (i, data) in images.enumerated() {
            content.append(["type": "text", "text": "第 \(i + 1) 页："])
            let source: [String: Any] = [
                "type": "base64",
                "media_type": "image/jpeg",
                "data": data.base64EncodedString(),
            ]
            content.append(["type": "image", "source": source])
        }
        content.append(["type": "text", "text": text])

        let message: [String: Any] = ["role": "user", "content": content]
        var body: [String: Any] = [
            "model": provider.model.trimmed,
            "max_tokens": maxTokens,
            "system": system,
            "messages": [message],
        ]
        if let schema {
            let format: [String: Any] = ["type": "json_schema", "schema": schema]
            body["output_config"] = ["format": format]
        }

        let url = try endpoint("v1/messages")
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = 300
        request.setValue("application/json", forHTTPHeaderField: "content-type")
        request.setValue(apiKey, forHTTPHeaderField: "x-api-key")
        request.setValue("2026-10-21", forHTTPHeaderField: "anthropic-version")

        // 官方地址才开启服务端拒答兜底（中转服务不一定支持这个 beta）
        if url.host() == "api.anthropic.com", Self.fallbackModels.contains(provider.model.trimmed) {
            request.setValue("server-side-fallback-2026-07-01", forHTTPHeaderField: "anthropic-beta")
            body["fallbacks"] = "default"
        }

        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        return request
    }

    private static func parseAnthropic(_ json: [String: Any]) throws -> String {
        switch json["stop_reason"] as? String {
        case "refusal":
            let details = json["stop_details"] as? [String: Any]
            throw AIError.refusal(details?["explanation"] as? String)
        case "max_tokens":
            throw AIError.truncated
        default:
            break
        }
        let blocks = json["content"] as? [[String: Any]] ?? []
        let text = blocks
            .filter { ($0["type"] as? String) == "text" }
            .compactMap { $0["text"] as? String }
            .joined()
        guard !text.isEmpty else { throw AIError.emptyResponse }
        return text
    }

    // MARK: - OpenAI 兼容

    private func openAIRequest(
        system: String, text: String, images: [Data], schema: [String: Any]?
    ) throws -> URLRequest {
        var systemText = system
        if let schema {
            // 不是每家都支持 JSON Schema，所以始终把格式要求写进提示词
            systemText += "\n\n只输出一个 JSON 对象，不要输出任何其他文字或代码块标记。JSON 必须符合以下 JSON Schema：\n" + Self.schemaString(schema)
        }

        var userContent: [[String: Any]] = []
        for (i, data) in images.enumerated() {
            userContent.append(["type": "text", "text": "第 \(i + 1) 页："])
            let imageURL: [String: Any] = ["url": "data:image/jpeg;base64," + data.base64EncodedString()]
            userContent.append(["type": "image_url", "image_url": imageURL])
        }
        userContent.append(["type": "text", "text": text])

        let systemMessage: [String: Any] = ["role": "system", "content": systemText]
        var userMessage: [String: Any] = ["role": "user"]
        if images.isEmpty {
            userMessage["content"] = text   // 纯文字时用字符串，兼容性最好
        } else {
            userMessage["content"] = userContent
        }

        var body: [String: Any] = [
            "model": provider.model.trimmed,
            "messages": [systemMessage, userMessage],
        ]
        if let schema {
            switch provider.jsonMode {
            case .schema:
                let jsonSchema: [String: Any] = ["name": "result", "strict": true, "schema": schema]
                let format: [String: Any] = ["type": "json_schema", "json_schema": jsonSchema]
                body["response_format"] = format
            case .object:
                body["response_format"] = ["type": "json_object"]
            case .prompt:
                break
            }
        }

        var request = URLRequest(url: try endpoint("chat/completions"))
        request.httpMethod = "POST"
        request.timeoutInterval = 300
        request.setValue("application/json", forHTTPHeaderField: "content-type")
        request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        return request
    }

    private static func parseOpenAI(_ json: [String: Any]) throws -> String {
        guard let choice = (json["choices"] as? [[String: Any]])?.first else {
            throw AIError.emptyResponse
        }
        switch choice["finish_reason"] as? String {
        case "length": throw AIError.truncated
        case "content_filter": throw AIError.refusal(nil)
        default: break
        }
        let message = choice["message"] as? [String: Any]
        var text = ""
        if let s = message?["content"] as? String {
            text = s
        } else if let parts = message?["content"] as? [[String: Any]] {
            text = parts.compactMap { $0["text"] as? String }.joined()
        }
        guard !text.trimmed.isEmpty else { throw AIError.emptyResponse }
        return text
    }
}
