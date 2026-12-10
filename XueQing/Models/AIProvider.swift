import Foundation
import Combine

// MARK: - 服务商定义

enum AIProviderKind: String, Codable, CaseIterable, Identifiable {
    case anthropic
    case openAICompatible

    var id: String { rawValue }

    var label: String {
        switch self {
        case .anthropic: "Claude（Anthropic 接口）"
        case .openAICompatible: "OpenAI 兼容接口"
        }
    }

    var shortLabel: String {
        switch self {
        case .anthropic: "Anthropic"
        case .openAICompatible: "OpenAI 兼容"
        }
    }
}

/// OpenAI 兼容接口下，如何要求模型输出 JSON
enum JSONMode: String, Codable, CaseIterable, Identifiable {
    case schema
    case object
    case prompt

    var id: String { rawValue }

    var label: String {
        switch self {
        case .schema: "JSON Schema（最严格）"
        case .object: "JSON 模式"
        case .prompt: "仅靠提示词"
        }
    }
}

struct AIProvider: Codable, Identifiable, Hashable {
    var id = UUID()
    var name: String
    var kind: AIProviderKind
    var baseURL: String
    var model: String
    var jsonMode: JSONMode = .object
    var supportsVision: Bool = true

    var keychainAccount: String { "apiKey.\(id.uuidString)" }

    var apiKey: String? { KeychainStore.load(account: keychainAccount) }

    var isConfigured: Bool {
        !model.trimmed.isEmpty && !baseURL.trimmed.isEmpty && !(apiKey ?? "").isEmpty
    }
}

/// 常用平台预设：只预填接口地址，模型名请到各平台控制台复制（模型更新很快，避免写死过期名称）
struct AIPreset: Identifiable {
    let id: String
    let name: String
    let kind: AIProviderKind
    let baseURL: String
    let model: String
    let jsonMode: JSONMode
    let supportsVision: Bool
    let note: String

    func makeProvider() -> AIProvider {
        AIProvider(
            name: name,
            kind: kind,
            baseURL: baseURL,
            model: model,
            jsonMode: jsonMode,
            supportsVision: supportsVision
        )
    }

    static let all: [AIPreset] = [
        AIPreset(id: "claude", name: "Claude", kind: .anthropic,
                 baseURL: "https://api.anthropic.com", model: "claude-opus-5-5",
                 jsonMode: .schema, supportsVision: true,
                 note: "支持图片，结构化输出最稳定"),
        AIPreset(id: "qwen", name: "通义千问", kind: .openAICompatible,
                 baseURL: "https://dashscope.aliyuncs.com/compatible-mode/v1", model: "",
                 jsonMode: .object, supportsVision: true,
                 note: "阿里云百炼；批改请选带 VL（视觉）的模型"),
        AIPreset(id: "doubao", name: "豆包", kind: .openAICompatible,
                 baseURL: "https://ark.cn-beijing.volces.com/api/v3", model: "",
                 jsonMode: .prompt, supportsVision: true,
                 note: "火山方舟；模型名填控制台的模型 ID 或接入点 ID"),
        AIPreset(id: "deepseek", name: "DeepSeek", kind: .openAICompatible,
                 baseURL: "https://api.deepseek.com/v1", model: "",
                 jsonMode: .object, supportsVision: false,
                 note: "便宜，适合生成学情总结（纯文字）"),
        AIPreset(id: "kimi", name: "Kimi", kind: .openAICompatible,
                 baseURL: "https://api.moonshot.cn/v1", model: "",
                 jsonMode: .object, supportsVision: true,
                 note: "月之暗面；批改请选支持图片的模型"),
        AIPreset(id: "zhipu", name: "智谱 GLM", kind: .openAICompatible,
                 baseURL: "https://open.bigmodel.cn/api/paas/v4", model: "",
                 jsonMode: .object, supportsVision: true,
                 note: "批改请选带 V（视觉）的模型"),
        AIPreset(id: "openai", name: "OpenAI", kind: .openAICompatible,
                 baseURL: "https://api.openai.com/v1", model: "",
                 jsonMode: .schema, supportsVision: true,
                 note: "支持 JSON Schema"),
        AIPreset(id: "gemini", name: "Gemini", kind: .openAICompatible,
                 baseURL: "https://generativelanguage.googleapis.com/v1beta/openai", model: "",
                 jsonMode: .object, supportsVision: true,
                 note: "Google 的 OpenAI 兼容地址"),
        AIPreset(id: "custom", name: "自定义", kind: .openAICompatible,
                 baseURL: "", model: "",
                 jsonMode: .prompt, supportsVision: true,
                 note: "任何 OpenAI 兼容服务，或你自己的中转"),
    ]
}

/// AI 用在哪个环节
enum AIRole {
    case analysis
    case report
}

// MARK: - 服务商列表存储（列表存 UserDefaults，Key 按服务商分别存钥匙串）

final class ProviderStore: ObservableObject {
    static let shared = ProviderStore()

    private enum Keys {
        static let providers = "ai.providers"
        static let analysisID = "ai.analysisProviderID"
        static let reportID = "ai.reportProviderID"
    }

    @Published var providers: [AIProvider] = [] {
        didSet { persist() }
    }
    @Published var analysisProviderID: UUID? {
        didSet { persist() }
    }
    @Published var reportProviderID: UUID? {
        didSet { persist() }
    }

    private init() {
        let defaults = UserDefaults.standard
        if let data = defaults.data(forKey: Keys.providers),
           let list = try? JSONDecoder().decode([AIProvider].self, from: data),
           !list.isEmpty {
            providers = list
        } else {
            providers = [Self.migratedDefaultProvider()]
        }
        analysisProviderID = defaults.string(forKey: Keys.analysisID).flatMap(UUID.init(uuidString:))
        reportProviderID = defaults.string(forKey: Keys.reportID).flatMap(UUID.init(uuidString:))
        persist()
    }

    func provider(for role: AIRole) -> AIProvider? {
        let id = role == .analysis ? analysisProviderID : reportProviderID
        return providers.first { $0.id == id } ?? providers.first
    }

    func upsert(_ provider: AIProvider) {
        if let i = providers.firstIndex(where: { $0.id == provider.id }) {
            providers[i] = provider
        } else {
            providers.append(provider)
        }
    }

    func delete(_ provider: AIProvider) {
        guard providers.count > 1 else { return }
        KeychainStore.delete(account: provider.keychainAccount)
        providers.removeAll { $0.id == provider.id }
        if analysisProviderID == provider.id { analysisProviderID = nil }
        if reportProviderID == provider.id { reportProviderID = nil }
    }

    private func persist() {
        let defaults = UserDefaults.standard
        defaults.set(try? JSONEncoder().encode(providers), forKey: Keys.providers)
        defaults.set(analysisProviderID?.uuidString, forKey: Keys.analysisID)
        defaults.set(reportProviderID?.uuidString, forKey: Keys.reportID)
    }

    /// 第一次启动：建一个 Claude 服务，并迁移旧版本的设置和 Key
    private static func migratedDefaultProvider() -> AIProvider {
        let defaults = UserDefaults.standard
        var claude = AIPreset.all[0].makeProvider()
        if let model = defaults.string(forKey: AppConfig.LegacyKeys.model).nonEmpty { claude.model = model }
        if let url = defaults.string(forKey: AppConfig.LegacyKeys.baseURL).nonEmpty { claude.baseURL = url }
        if let oldKey = KeychainStore.load(), !oldKey.isEmpty {
            KeychainStore.save(oldKey, account: claude.keychainAccount)
            KeychainStore.delete()
        }
        return claude
    }
}
