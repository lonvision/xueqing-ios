import SwiftUI
import SwiftData

/// 「拍作业」主页（暗夜星卷视觉版）：暗夜星卷作业录入舱、科目快捷胶囊、极简扁平相机连拍与今日列表。
struct CaptureHomeView: View {
    @Query(sort: \ClassGroup.createdAt) private var classes: [ClassGroup]
    @Query(sort: \Submission.date, order: .reverse) private var allSubmissions: [Submission]

    @ObservedObject private var providerStore = ProviderStore.shared
    @AppStorage(AppConfig.Keys.defaultSubject) private var subject = "数学"
    @AppStorage(AppConfig.Keys.grade) private var grade = ""
    @AppStorage(AppConfig.Keys.autoAnalyze) private var autoAnalyze = false

    @State private var selectedClassID: PersistentIdentifier?
    @State private var title = ""
    @State private var showingBatch = false
    @State private var showingCustomSubject = false
    @State private var customSubjectDraft = ""

    private var selectedClass: ClassGroup? {
        classes.first { $0.persistentModelID == selectedClassID } ?? classes.first
    }

    private var todaySubmissions: [Submission] {
        allSubmissions.filter { Calendar.current.isDateInToday($0.date) }
    }

    private var effectiveTitle: String {
        title.trimmed.isEmpty ? "\(Date.now.dayLabel)作业" : title.trimmed
    }

    private var subjectOptions: [String] {
        let base = AppConfig.quickSubjects
        return (!subject.trimmed.isEmpty && !base.contains(subject)) ? base + [subject] : base
    }

    private var analysisProvider: AIProvider? {
        providerStore.provider(for: .analysis)
    }

    var body: some View {
        NavigationStack {
            ZStack {
                XueQingTheme.pageBackground.ignoresSafeArea()

                if classes.isEmpty {
                    ContentUnavailableView(
                        "先添加班级和学生",
                        systemImage: "person.2",
                        description: Text("到「学生」页新建班级并导入名单")
                    )
                } else {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 16) {
                            headerBar
                            heroCard
                            todaySection
                        }
                        .padding(.horizontal, 16)
                        .padding(.top, 8)
                        .padding(.bottom, 24)
                    }
                }
            }
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: Submission.self) { SubmissionDetailView(submission: $0) }
            .onAppear {
                if selectedClassID == nil { selectedClassID = classes.first?.persistentModelID }
            }
            .fullScreenCover(isPresented: $showingBatch) {
                if let group = selectedClass {
                    BatchCaptureView(
                        students: group.sortedStudents,
                        subject: subject.trimmed.isEmpty ? "数学" : subject.trimmed,
                        title: effectiveTitle
                    )
                }
            }
            .alert("自定义科目", isPresented: $showingCustomSubject) {
                TextField("科目名称（如：科学、物理）", text: $customSubjectDraft)
                Button("取消", role: .cancel) {}
                Button("确定") {
                    let clean = customSubjectDraft.trimmed
                    if !clean.isEmpty { subject = clean }
                }
            }
        }
    }

    private var headerBar: some View {
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 2) {
                Text("拍作业")
                    .font(.system(size: 26, weight: .heavy))
                    .foregroundStyle(XueQingTheme.textPrimary)
                Text(grade.trimmed.isEmpty ? Date.now.dayLabel : "\(Date.now.dayLabel) · \(grade.trimmed)")
                    .font(.caption)
                    .foregroundStyle(XueQingTheme.textSecondary)
            }
            Spacer()
            if let provider = analysisProvider {
                HStack(spacing: 5) {
                    Image(systemName: "sparkles")
                        .font(.caption2.weight(.semibold))
                    Text(provider.isConfigured ? "\(provider.name) 视觉" : "待配置 AI")
                        .font(.caption.weight(.semibold))
                }
                .foregroundStyle(XueQingTheme.chipForeground)
                .padding(.horizontal, 11)
                .padding(.vertical, 6)
                .background(XueQingTheme.chipBackground, in: Capsule())
            }
        }
        .padding(.horizontal, 4)
    }

    private var heroCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            StarryHeroCard {
                HStack {
                    HStack(spacing: 5) {
                        Image(systemName: "sparkles")
                            .font(.caption)
                            .foregroundStyle(XueQingTheme.starlightGold)
                        Text("本次作业录入舱")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(Color(hex: 0xC7D2FE))
                    }
                    Spacer()
                    Menu {
                        ForEach(classes) { group in
                            Button {
                                selectedClassID = group.persistentModelID
                            } label: {
                                if selectedClass?.persistentModelID == group.persistentModelID {
                                    Label("\(group.name)（\(group.students.count)人）", systemImage: "checkmark")
                                } else {
                                    Text("\(group.name)（\(group.students.count)人）")
                                }
                            }
                        }
                    } label: {
                        HStack(spacing: 4) {
                            Text("\(selectedClass?.name ?? "选班级") · \(selectedClass?.students.count ?? 0)人")
                                .font(.caption.weight(.medium))
                            Image(systemName: "chevron.down")
                                .font(.caption2.weight(.semibold))
                        }
                        .foregroundStyle(.white)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(Color.white.opacity(0.14), in: Capsule())
                    }
                }
                .padding(.bottom, 14)

                // 科目快捷胶囊条
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(subjectOptions, id: \.self) { opt in
                            let active = subject == opt
                            Button {
                                subject = opt
                            } label: {
                                Text(opt)
                                    .font(.caption.weight(active ? .bold : .medium))
                                    .foregroundStyle(active ? .white : Color(hex: 0xE2E8F0))
                                    .padding(.horizontal, 14)
                                    .padding(.vertical, 7)
                                    .background(
                                        active ? XueQingTheme.nebulaIndigo : Color.white.opacity(0.10),
                                        in: Capsule()
                                    )
                            }
                            .buttonStyle(.plain)
                        }

                        Button {
                            customSubjectDraft = subject
                            showingCustomSubject = true
                        } label: {
                            Text("+ 自定义")
                                .font(.caption.weight(.medium))
                                .foregroundStyle(Color(hex: 0xCBD5E1))
                                .padding(.horizontal, 12)
                                .padding(.vertical, 7)
                                .background(Color.white.opacity(0.08), in: Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.bottom, 12)

                // 半透明作业标题输入框
                HStack(spacing: 8) {
                    TextField(
                        "",
                        text: $title,
                        prompt: Text("作业名（可选，默认 \(Date.now.dayLabel)作业）").foregroundStyle(Color(hex: 0x94A3B8))
                    )
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.white)
                    .tint(.white)

                    Image(systemName: "pencil")
                        .font(.caption)
                        .foregroundStyle(Color(hex: 0x94A3B8))
                }
                .padding(.horizontal, 13)
                .padding(.vertical, 11)
                .background(Color.white.opacity(0.09), in: RoundedRectangle(cornerRadius: 13, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 13, style: .continuous)
                        .stroke(Color.white.opacity(0.16), lineWidth: 1)
                )
                .padding(.bottom, 14)

                // 极简扁平相机连拍主按钮
                Button {
                    showingBatch = true
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "camera")
                            .font(.body.weight(.semibold))
                            .environment(\.symbolVariants, .none)
                        Text("按名单连拍")
                            .font(.subheadline.weight(.bold))
                    }
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 13)
                    .background(
                        (selectedClass?.students.isEmpty ?? true)
                            ? AnyShapeStyle(Color.white.opacity(0.18))
                            : AnyShapeStyle(XueQingTheme.primaryActionGradient),
                        in: RoundedRectangle(cornerRadius: 15, style: .continuous)
                    )
                }
                .buttonStyle(.plain)
                .disabled(selectedClass?.students.isEmpty ?? true)
            }

            Text(
                (selectedClass?.students.isEmpty ?? true)
                    ? "当前班级还没有学生，请先到「学生」页添加或导入名单。"
                    : (autoAnalyze
                        ? "按学生顺序依次扫描，拍完一位自动切到下一位，拍完后自动 AI 批改。"
                        : "按学生顺序依次扫描，拍完一位自动切到下一位。拍完只保存照片，需要时再点「AI 批改」。")
            )
            .font(.caption)
            .foregroundStyle(XueQingTheme.textSecondary)
            .padding(.horizontal, 6)
        }
    }

    private var todaySection: some View {
        let ungraded = todaySubmissions.filter(\.needsGrading)
        let gradedCount = todaySubmissions.filter { $0.status == .done }.count

        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("今天已录入 \(todaySubmissions.count) 份")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(XueQingTheme.textSecondary)
                Spacer()
                if !todaySubmissions.isEmpty {
                    Text("\(gradedCount) 已批 · \(ungraded.count) 待批")
                        .font(.caption)
                        .foregroundStyle(XueQingTheme.textSecondary)
                }
            }
            .padding(.horizontal, 4)

            if !ungraded.isEmpty {
                Button {
                    AnalysisCoordinator.shared.enqueueAll(ungraded)
                } label: {
                    HStack {
                        HStack(spacing: 6) {
                            Image(systemName: "sparkles")
                                .foregroundStyle(XueQingTheme.starlightGold)
                            Text("AI 批改未批改（\(ungraded.count) 份）")
                                .font(.subheadline.weight(.bold))
                        }
                        Spacer()
                        Text("一键排队")
                            .font(.caption2.weight(.semibold))
                            .padding(.horizontal, 9)
                            .padding(.vertical, 4)
                            .background(Color.white.opacity(0.22), in: Capsule())
                    }
                    .foregroundStyle(.white)
                    .padding(.horizontal, 15)
                    .padding(.vertical, 12)
                    .background(XueQingTheme.aiMagicGradient, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                }
                .buttonStyle(.plain)
            }

            if !todaySubmissions.isEmpty {
                XueQingCard(padding: 0) {
                    ForEach(Array(todaySubmissions.enumerated()), id: \.element.persistentModelID) { idx, sub in
                        NavigationLink(value: sub) {
                            SubmissionRow(submission: sub, showStudent: true)
                                .padding(.horizontal, 14)
                                .padding(.vertical, 12)
                        }
                        .buttonStyle(.plain)

                        if idx < todaySubmissions.count - 1 {
                            Divider()
                                .padding(.horizontal, 14)
                        }
                    }
                }
            }
        }
    }
}
