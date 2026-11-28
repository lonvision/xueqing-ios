import SwiftUI

struct SettingsView: View {
    @State private var apiKey = KeychainStore.load() ?? ""
    @AppStorage(AppConfig.Keys.model) private var model = AppConfig.defaultModel
    @AppStorage(AppConfig.Keys.baseURL) private var baseURL = AppConfig.defaultBaseURL
    @AppStorage(AppConfig.Keys.grade) private var grade = ""
    @AppStorage(AppConfig.Keys.audience) private var audience = "家长"

    @State private var errorTypes = AppConfig.errorTypes
    @State private var newType = ""
    @State private var testing = false
    @State private var testResult: String?

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    SecureField("API Key", text: $apiKey)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .onChange(of: apiKey) { _, value in KeychainStore.save(value.trimmed) }

                    Button {
                        Task { await testConnection() }
                    } label: {
                        if testing {
                            HStack { ProgressView(); Text("测试中…") }
                        } else {
                            Text("测试连接")
                        }
                    }
                    .disabled(testing || apiKey.trimmed.isEmpty)

                    if let testResult {
                        Text(testResult).font(.footnote).foregroundStyle(.secondary)
                    }
                } header: {
                    Text("AI 服务")
                } footer: {
                    Text("Key 只保存在本机钥匙串里，不会上传到别处。")
                }

                Section {
                    TextField("模型", text: $model)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    TextField("API 地址", text: $baseURL)
                        .keyboardType(.URL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                } header: {
                    Text("模型与地址")
                } footer: {
                    Text("默认 \(AppConfig.defaultModel)。想省钱可以改成 claude-haiku-5-5，先用真实作业对比一下准确率。用自建中转时修改 API 地址。")
                }

                Section("教学信息") {
                    TextField("年级（如：四年级）", text: $grade)
                    Picker("报告读者", selection: $audience) {
                        Text("家长").tag("家长")
                        Text("老师自己").tag("老师")
                    }
                }

                Section {
                    ForEach(errorTypes, id: \.self) { Text($0) }
                        .onDelete { offsets in
                            errorTypes.remove(atOffsets: offsets)
                            AppConfig.errorTypes = errorTypes
                        }
                        .onMove { from, to in
                            errorTypes.move(fromOffsets: from, toOffset: to)
                            AppConfig.errorTypes = errorTypes
                        }
                    HStack {
                        TextField("新增错误类型", text: $newType)
                        Button("添加") {
                            let t = newType.trimmed
                            guard !t.isEmpty, !errorTypes.contains(t) else { return }
                            errorTypes.append(t)
                            AppConfig.errorTypes = errorTypes
                            newType = ""
                        }
                    }
                    Button("恢复默认") {
                        errorTypes = AppConfig.defaultErrorTypes
                        AppConfig.errorTypes = errorTypes
                    }
                } header: {
                    Text("错误类型")
                } footer: {
                    Text("AI 只会从这些类型中选择，这样每周的统计才可比较。")
                }

                Section("关于") {
                    LabeledContent("版本", value: Bundle.main.appVersion)
                }
            }
            .navigationTitle("设置")
        }
    }

    private func testConnection() async {
        testing = true
        defer { testing = false }
        do {
            let client = try ClaudeClient.fromSettings()
            let reply = try await client.complete(
                system: "你是连接测试助手。",
                content: [ClaudeClient.textBlock("请只回复：连接成功")],
                maxTokens: 2000
            )
            testResult = "✅ \(reply.trimmed)（\(client.model)）"
        } catch {
            testResult = "❌ \(error.localizedDescription)"
        }
    }
}
