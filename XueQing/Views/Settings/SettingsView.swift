import SwiftUI

/// 「设置」主页（暗夜星卷视觉版）：外观主题三档切换、左右双 AI 角色分工卡片与全部设置项。
struct SettingsView: View {
    @ObservedObject private var store = ProviderStore.shared
    @AppStorage(AppConfig.Keys.grade) private var grade = ""
    @AppStorage(AppConfig.Keys.audience) private var audience = "家长"
    @AppStorage(AppConfig.Keys.autoAnalyze) private var autoAnalyze = false
    @AppStorage(AppConfig.Keys.themeMode) private var themeModeRaw = AppThemeMode.dark.rawValue
    @AppStorage(AppConfig.Keys.ocrEngine) private var ocrEngineRaw = OCREngine.paddle.rawValue

    @State private var errorTypes = AppConfig.errorTypes
    @State private var newType = ""

    var body: some View {
        NavigationStack {
            Form {
                // 0. 外观主题切换（跟随系统 / 星云浅境 / 暗夜星卷）
                Section("外观主题") {
                    HStack(spacing: 8) {
                        ForEach(AppThemeMode.allCases) { mode in
                            let active = themeModeRaw == mode.rawValue
                            Button {
                                themeModeRaw = mode.rawValue
                            } label: {
                                Text(mode.label)
                                    .font(.caption.weight(active ? .bold : .medium))
                                    .foregroundStyle(active ? .white : XueQingTheme.textSecondary)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 9)
                                    .background(
                                        active ? XueQingTheme.nebulaIndigo : XueQingTheme.cardAltBackground,
                                        in: Capsule()
                                    )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .listRowBackground(XueQingTheme.cardBackground)
                }

                // 1. AI 服务双角色分工
                Section {
                    HStack(spacing: 10) {
                        roleTile(
                            icon: "camera",
                            roleTitle: "作业视觉批改",
                            providerName: store.provider(for: .analysis)?.name ?? "未选择",
                            subtitle: (store.provider(for: .analysis)?.supportsVision == true) ? "支持图片识别" : "不支持图片",
                            subtitleColor: (store.provider(for: .analysis)?.supportsVision == true) ? XueQingTheme.emeraldGreen : XueQingTheme.starlightAmber
                        )
                        roleTile(
                            icon: "doc.text",
                            roleTitle: "学情总结撰写",
                            providerName: store.provider(for: .report)?.name ?? "未选择",
                            subtitle: "纯文本高性价比",
                            subtitleColor: XueQingTheme.barSkyEnd
                        )
                    }
                    .listRowInsets(EdgeInsets(top: 10, leading: 12, bottom: 10, trailing: 12))
                    .listRowBackground(XueQingTheme.cardBackground)

                    Picker("作业批改", selection: roleBinding(.analysis)) {
                        ForEach(store.providers) { p in
                            Text(p.name).tag(Optional(p.id))
                        }
                    }
                    .listRowBackground(XueQingTheme.cardBackground)

                    Picker("学情总结", selection: roleBinding(.report)) {
                        ForEach(store.providers) { p in
                            Text(p.name).tag(Optional(p.id))
                        }
                    }
                    .listRowBackground(XueQingTheme.cardBackground)

                    NavigationLink {
                        ProviderListView()
                    } label: {
                        LabeledContent("管理 AI 服务", value: "\(store.providers.count) 个")
                    }
                    .listRowBackground(XueQingTheme.cardBackground)

                    if let p = store.provider(for: .analysis), !p.supportsVision {
                        Label("「\(p.name)」不支持图片，不能批改作业", systemImage: "exclamationmark.triangle")
                            .foregroundStyle(.orange)
                            .font(.footnote)
                            .listRowBackground(XueQingTheme.cardBackground)
                    }
                    ForEach(unconfiguredInUse, id: \.id) { p in
                        Label("「\(p.name)」还没填完（模型或 API Key）", systemImage: "exclamationmark.circle")
                            .foregroundStyle(.orange)
                            .font(.footnote)
                            .listRowBackground(XueQingTheme.cardBackground)
                    }
                } header: {
                    Text("AI 服务角色分工")
                } footer: {
                    Text("批改作业需要支持图片的模型；学情总结只处理文字，可以选更便宜的服务。")
                }

                // 2. 批改方式
                Section {
                    Toggle("拍完照自动 AI 批改", isOn: $autoAnalyze)
                        .listRowBackground(XueQingTheme.cardBackground)
                } header: {
                    Text("批改方式")
                } footer: {
                    Text(autoAnalyze
                         ? "拍完每份作业会立即加入 AI 批改队列。"
                         : "拍完只保存照片。需要时在作业详情、今日列表、学生页或报告页点「AI 批改」，也可以手动录入结果。")
                }

                // 本机文字识别
                Section {
                    Picker("识别引擎", selection: $ocrEngineRaw) {
                        ForEach(OCREngine.allCases) { Text($0.label).tag($0.rawValue) }
                    }
                    .listRowBackground(XueQingTheme.cardBackground)
                    NavigationLink {
                        OCRTestView()
                    } label: {
                        Label("文字识别测试", systemImage: "text.viewfinder")
                    }
                    .listRowBackground(XueQingTheme.cardBackground)
                } header: {
                    Text("本机文字识别")
                } footer: {
                    Text("用于导入照片时自动识别科目，全部在手机上完成，不联网、不花 API 费用。\(OCREngine(rawValue: ocrEngineRaw)?.detail ?? "")。")
                }

                // 3. 教学信息
                Section("教学信息") {
                    TextField("年级（如：四年级）", text: $grade)
                        .listRowBackground(XueQingTheme.cardBackground)
                    Picker("报告读者", selection: $audience) {
                        Text("家长").tag("家长")
                        Text("老师自己").tag("老师")
                    }
                    .listRowBackground(XueQingTheme.cardBackground)
                }

                // 4. 错误类型
                Section {
                    ForEach(errorTypes, id: \.self) {
                        Text($0)
                            .listRowBackground(XueQingTheme.cardBackground)
                    }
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
                    .listRowBackground(XueQingTheme.cardBackground)

                    Button("恢复默认") {
                        errorTypes = AppConfig.defaultErrorTypes
                        AppConfig.errorTypes = errorTypes
                    }
                    .listRowBackground(XueQingTheme.cardBackground)
                } header: {
                    Text("统一错误归类标签")
                } footer: {
                    Text("AI 只会从这些类型中选择，这样不同时间段的统计才可比较。")
                }

                // 5. 关于
                Section("关于") {
                    LabeledContent("版本", value: Bundle.main.appVersion)
                        .listRowBackground(XueQingTheme.cardBackground)
                    LabeledContent("http 访问", value: Bundle.main.allowsHTTP ? "已允许" : "未允许")
                        .listRowBackground(XueQingTheme.cardBackground)
                }
            }
            .scrollContentBackground(.hidden)
            .background(XueQingTheme.pageBackground.ignoresSafeArea())
            .navigationTitle("设置")
        }
    }

    private func roleTile(
        icon: String,
        roleTitle: String,
        providerName: String,
        subtitle: String,
        subtitleColor: Color
    ) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 4) {
                Image(systemName: icon)
                    .font(.caption2)
                    .environment(\.symbolVariants, .none)
                Text(roleTitle)
                    .font(.caption2)
            }
            .foregroundStyle(XueQingTheme.textSecondary)

            Text(providerName)
                .font(.subheadline.weight(.bold))
                .foregroundStyle(XueQingTheme.textPrimary)
                .lineLimit(1)

            Text(subtitle)
                .font(.caption2.weight(.medium))
                .foregroundStyle(subtitleColor)
        }
        .padding(11)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(XueQingTheme.cardAltBackground, in: RoundedRectangle(cornerRadius: 13, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 13, style: .continuous)
                .stroke(XueQingTheme.subtleBorder, lineWidth: 1)
        )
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
