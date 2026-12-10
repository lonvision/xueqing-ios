import SwiftUI

/// AI 服务列表：查看、添加（从预设）、编辑、删除
struct ProviderListView: View {
    @ObservedObject private var store = ProviderStore.shared
    @State private var editing: EditTarget?

    var body: some View {
        List {
            Section {
                ForEach(store.providers) { provider in
                    Button {
                        editing = EditTarget(provider: provider, isNew: false)
                    } label: {
                        ProviderRow(provider: provider, roles: roles(of: provider))
                    }
                    .tint(.primary)
                }
                .onDelete { offsets in
                    let list = store.providers
                    for i in offsets { store.delete(list[i]) }
                }
                .deleteDisabled(store.providers.count <= 1)
            } header: {
                Text("已添加")
            } footer: {
                Text("左滑删除，至少保留一个。")
            }

            Section {
                ForEach(AIPreset.all) { preset in
                    Button {
                        editing = EditTarget(provider: preset.makeProvider(), isNew: true)
                    } label: {
                        VStack(alignment: .leading, spacing: 2) {
                            Label(preset.name, systemImage: "plus.circle")
                            Text(preset.note)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .tint(.primary)
                }
            } header: {
                Text("添加服务")
            } footer: {
                Text("除 Claude 外均使用 OpenAI 兼容接口。模型名称请到对应平台控制台复制。")
            }
        }
        .navigationTitle("AI 服务")
        .sheet(item: $editing) { target in
            ProviderEditView(draft: target.provider, isNew: target.isNew)
        }
    }

    private func roles(of provider: AIProvider) -> [String] {
        var result: [String] = []
        if store.provider(for: .analysis)?.id == provider.id { result.append("批改") }
        if store.provider(for: .report)?.id == provider.id { result.append("学情总结") }
        return result
    }
}

private struct EditTarget: Identifiable {
    let provider: AIProvider
    let isNew: Bool
    var id: UUID { provider.id }
}

private struct ProviderRow: View {
    let provider: AIProvider
    let roles: [String]

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(provider.name)
                    ForEach(roles, id: \.self) { role in
                        Text(role)
                            .font(.caption2.weight(.medium))
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Color.accentColor.opacity(0.15), in: Capsule())
                            .foregroundStyle(Color.accentColor)
                    }
                }
                Text("\(provider.kind.shortLabel) · \(provider.model.isEmpty ? "未填模型" : provider.model)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            if provider.supportsVision {
                Image(systemName: "photo").foregroundStyle(.secondary)
            }
            if !provider.isConfigured {
                Image(systemName: "exclamationmark.circle.fill").foregroundStyle(.orange)
            }
        }
    }
}

/// 添加或编辑一个 AI 服务
struct ProviderEditView: View {
    @Environment(\.dismiss) private var dismiss

    @State private var draft: AIProvider
    @State private var apiKey: String
    let isNew: Bool

    @State private var testing = false
    @State private var testResult: String?

    init(draft: AIProvider, isNew: Bool) {
        _draft = State(initialValue: draft)
        _apiKey = State(initialValue: draft.apiKey ?? "")
        self.isNew = isNew
    }

    private var canSave: Bool {
        !draft.name.trimmed.isEmpty && !draft.baseURL.trimmed.isEmpty && !draft.model.trimmed.isEmpty
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("基本信息") {
                    TextField("名称", text: $draft.name)
                    Picker("接口类型", selection: $draft.kind) {
                        ForEach(AIProviderKind.allCases) { kind in
                            Text(kind.label).tag(kind)
                        }
                    }
                }

                Section {
                    TextField("API 地址", text: $draft.baseURL)
                        .keyboardType(.URL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    TextField("模型名称", text: $draft.model)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    SecureField("API Key", text: $apiKey)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                } header: {
                    Text("连接")
                } footer: {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(draft.kind == .anthropic
                             ? "地址填到域名即可，例如 https://api.anthropic.com，程序会自动拼接 /v1/messages。"
                             : "地址一般以 /v1 结尾（以平台文档为准），程序会自动拼接 /chat/completions。Key 只保存在本机钥匙串。")
                        Text("支持 http 和 https，例如局域网地址 http://192.168.1.10:8000/v1。")
                        if draft.baseURL.trimmed.lowercased().hasPrefix("http://") {
                            Label("http 不加密：API Key 和作业照片会以明文传输，建议只在家里或学校的局域网内使用。", systemImage: "exclamationmark.triangle")
                                .foregroundStyle(.orange)
                        }
                    }
                }

                Section {
                    Toggle("支持图片（可用于批改作业）", isOn: $draft.supportsVision)
                    if draft.kind == .openAICompatible {
                        Picker("JSON 输出方式", selection: $draft.jsonMode) {
                            ForEach(JSONMode.allCases) { mode in
                                Text(mode.label).tag(mode)
                            }
                        }
                    }
                } header: {
                    Text("能力")
                } footer: {
                    if draft.kind == .openAICompatible {
                        Text("批改结果需要 JSON 格式。测试时如果「JSON 输出」报错，就依次换成「JSON 模式」或「仅靠提示词」。")
                    }
                }

                Section {
                    Button {
                        Task { await runTest() }
                    } label: {
                        if testing {
                            HStack { ProgressView(); Text("测试中…") }
                        } else {
                            Text("测试连接与 JSON 输出")
                        }
                    }
                    .disabled(testing || !canSave || apiKey.trimmed.isEmpty)

                    if let testResult {
                        Text(testResult)
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                            .textSelection(.enabled)
                    }
                }
            }
            .navigationTitle(isNew ? "添加 AI 服务" : "编辑 AI 服务")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") {
                        draft.name = draft.name.trimmed
                        draft.baseURL = draft.baseURL.trimmed
                        draft.model = draft.model.trimmed
                        ProviderStore.shared.upsert(draft)
                        KeychainStore.save(apiKey.trimmed, account: draft.keychainAccount)
                        dismiss()
                    }
                    .disabled(!canSave)
                }
            }
        }
    }

    private func runTest() async {
        testing = true
        defer { testing = false }
        var lines: [String] = []
        do {
            let client = try AIClient.make(provider: draft, apiKey: apiKey)

            let reply = try await client.complete(
                system: "你是连接测试助手。",
                text: "请只回复：连接成功",
                maxTokens: 2000
            )
            lines.append("✅ 连接：\(reply.trimmed.prefix(40))")

            let json = try await client.complete(
                system: "你是连接测试助手。",
                text: "判断 1+1 是否等于 2，按格式返回结果。",
                schema: Self.testSchema,
                maxTokens: 2000
            )
            let result = try AIClient.decodeJSON(TestResult.self, from: json)
            lines.append("✅ JSON 输出：answer = \(result.answer)")
        } catch {
            lines.append("❌ \(error.localizedDescription)")
        }
        testResult = lines.joined(separator: "\n")
    }

    private struct TestResult: Decodable {
        let answer: Bool
    }

    private static var testSchema: [String: Any] {
        let json = #"{"type":"object","properties":{"answer":{"type":"boolean"}},"required":["answer"],"additionalProperties":false}"#
        return (try? JSONSerialization.jsonObject(with: Data(json.utf8))) as? [String: Any] ?? [:]
    }
}
