import SwiftUI

struct SettingsView: View {
    @ObservedObject private var store = ProviderStore.shared
    @AppStorage(AppConfig.Keys.grade) private var grade = ""
    @AppStorage(AppConfig.Keys.audience) private var audience = "家长"
    @AppStorage(AppConfig.Keys.autoAnalyze) private var autoAnalyze = false

    @State private var errorTypes = AppConfig.errorTypes
    @State private var newType = ""

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("作业批改", selection: roleBinding(.analysis)) {
                        ForEach(store.providers) { p in
                            Text(p.name).tag(Optional(p.id))
                        }
                    }
                    Picker("周报生成", selection: roleBinding(.report)) {
                        ForEach(store.providers) { p in
                            Text(p.name).tag(Optional(p.id))
                        }
                    }
                    NavigationLink {
                        ProviderListView()
                    } label: {
                        LabeledContent("管理 AI 服务", value: "\(store.providers.count) 个")
                    }

                    if let p = store.provider(for: .analysis), !p.supportsVision {
                        Label("「\(p.name)」不支持图片，不能批改作业", systemImage: "exclamationmark.triangle")
                            .foregroundStyle(.orange)
                            .font(.footnote)
                    }
                    ForEach(unconfiguredInUse, id: \.id) { p in
                        Label("「\(p.name)」还没填完（模型或 API Key）", systemImage: "exclamationmark.circle")
                            .foregroundStyle(.orange)
                            .font(.footnote)
                    }
                } header: {
                    Text("AI 服务")
                } footer: {
                    Text("批改作业需要支持图片的模型；周报只处理文字，可以选更便宜的服务。")
                }

                Section {
                    Toggle("拍完照自动 AI 批改", isOn: $autoAnalyze)
                } header: {
                    Text("批改方式")
                } footer: {
                    Text(autoAnalyze
                         ? "拍完每份作业会立即加入 AI 批改队列。"
                         : "拍完只保存照片。需要时在作业详情、今日列表、学生页或报告页点「AI 批改」，也可以手动录入结果。")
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
                    LabeledContent("http 访问", value: Bundle.main.allowsHTTP ? "已允许" : "未允许")
                }
            }
            .navigationTitle("设置")
        }
    }

    private var unconfiguredInUse: [AIProvider] {
        var result: [AIProvider] = []
        for role in [AIRole.analysis, AIRole.report] {
            if let p = store.provider(for: role), !p.isConfigured, !result.contains(where: { $0.id == p.id }) {
                result.append(p)
            }
        }
        return result
    }

    private func roleBinding(_ role: AIRole) -> Binding<UUID?> {
        Binding(
            get: { store.provider(for: role)?.id },
            set: { id in
                switch role {
                case .analysis: store.analysisProviderID = id
                case .report: store.reportProviderID = id
                }
            }
        )
    }
}
