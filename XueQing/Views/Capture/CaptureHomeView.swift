import SwiftUI
import SwiftData

/// 「今日」首页：连拍进度、今天的批改情况、今天录入的作业
struct CaptureHomeView: View {
    @Query(sort: \ClassGroup.createdAt) private var classes: [ClassGroup]
    @Query(sort: \Submission.date, order: .reverse) private var allSubmissions: [Submission]

    @AppStorage(AppConfig.Keys.defaultSubject) private var subject = "数学"
    @AppStorage(AppConfig.Keys.autoAnalyze) private var autoAnalyze = false
    @AppStorage(SelectedClass.key) private var selectedClassName = ""
    @State private var title = ""
    @State private var showingBatch = false
    @State private var showingSettings = false
    @State private var batchStart = 0

    private var selectedClass: ClassGroup? {
        SelectedClass.resolve(classes, name: selectedClassName)
    }

    /// 今天录入的、属于当前班级的作业
    private var todaySubmissions: [Submission] {
        let id = selectedClass?.persistentModelID
        return allSubmissions.filter {
            Calendar.current.isDateInToday($0.date) && $0.student?.classGroup?.persistentModelID == id
        }
    }

    private var effectiveTitle: String {
        title.trimmed.isEmpty ? "\(Date.now.dayLabel)作业" : title.trimmed
    }

    private var students: [Student] {
        selectedClass?.sortedStudents ?? []
    }

    /// 今天已经拍过当前科目的学生
    private var capturedIDs: Set<PersistentIdentifier> {
        let subj = subject.trimmed
        return Set(students
            .filter { $0.todaySubmissions.contains { $0.subject == subj } }
            .map(\.persistentModelID))
    }

    /// 下一位还没拍的学生
    private var nextIndex: Int? {
        let done = capturedIDs
        return students.firstIndex { !done.contains($0.persistentModelID) }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    Text(Date.now.dayWithWeekday)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .padding(.top, -8)

                    if selectedClass != nil {
                        heroCard
                        metrics
                        ungradedBanner
                        todayList
                    }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 24)
            }
            .background(Theme.background)
            .navigationTitle("今日作业")
            .navigationDestination(for: Submission.self) { SubmissionDetailView(submission: $0) }
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    ClassMenu(classes: classes, selectedName: $selectedClassName)
                }
            }
            .overlay {
                if classes.isEmpty {
                    ContentUnavailableView(
                        "先添加班级和学生",
                        systemImage: "person.2",
                        description: Text("到「学生」页新建班级并导入名单")
                    )
                }
            }
            .sheet(isPresented: $showingSettings) {
                assignmentSheet
            }
            .fullScreenCover(isPresented: $showingBatch) {
                BatchCaptureView(
                    students: students,
                    subject: subject.trimmed,
                    title: effectiveTitle,
                    startIndex: batchStart,
                    alreadyCaptured: capturedIDs
                )
            }
        }
    }

    // MARK: - 主卡片：连拍进度

    private var heroCard: some View {
        let total = students.count
        let done = capturedIDs.count
        return StarryHeroCard {
          VStack(alignment: .leading, spacing: 12) {
            Button {
                showingSettings = true
            } label: {
                HStack(spacing: 8) {
                    heroChip(subject.trimmed.isEmpty ? "未设科目" : subject.trimmed)
                    heroChip(effectiveTitle)
                    Image(systemName: "pencil")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.white.opacity(0.85))
                }
            }
            .buttonStyle(.plain)
            .accessibilityLabel("修改科目和作业名")

            HStack(alignment: .firstTextBaseline) {
                Text("按名单连拍")
                    .font(.title2.bold())
                Spacer()
                Text("已拍 \(done) / \(total) 人")
                    .font(.subheadline)
                    .opacity(0.9)
            }

            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(.white.opacity(0.18))
                    Capsule().fill(XueQingTheme.progressSpectrumGradient)
                        .frame(width: geo.size.width * CGFloat(done) / CGFloat(max(total, 1)))
                }
            }
            .frame(height: 8)
            .accessibilityHidden(true)

            Button {
                batchStart = nextIndex ?? 0
                showingBatch = true
            } label: {
                Label(heroButtonTitle, systemImage: "camera")
                    .font(.headline)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .frame(maxWidth: .infinity, minHeight: 48)
                    .foregroundStyle(Theme.accent)
                    .background(.white, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            }
            .buttonStyle(.plain)
            .disabled(students.isEmpty)

            Text(autoAnalyze ? "拍完一位自动切到下一位，并在后台 AI 批改。" : "拍完一位自动切到下一位，照片先保存，需要时再 AI 批改。")
                .font(.caption)
                .foregroundStyle(Color(hex: 0xC7D2FE))
          }
          .foregroundStyle(.white)
        }
    }

    private var heroButtonTitle: String {
        if students.isEmpty { return "班级里还没有学生" }
        guard let i = nextIndex else { return "全部拍完 · 再拍一轮" }
        if capturedIDs.isEmpty { return "开始连拍" }
        return "继续连拍 · 从「\(students[i].name)」开始"
    }

    private func heroChip(_ text: String) -> some View {
        Text(text)
            .font(.caption.weight(.medium))
            .lineLimit(1)
            .padding(.horizontal, 9)
            .padding(.vertical, 3)
            .background(.white.opacity(0.18), in: Capsule())
    }

    // MARK: - 数字

    private var metrics: some View {
        let subs = todaySubmissions
        return HStack(spacing: 10) {
            MetricTile(title: "已拍", value: "\(subs.count)")
            MetricTile(title: "未批改", value: "\(subs.filter(\.needsGrading).count)", tint: Theme.warning)
            MetricTile(title: "已批改", value: "\(subs.filter { $0.status == .done }.count)", tint: Theme.success)
        }
    }

    @ViewBuilder
    private var ungradedBanner: some View {
        let ungraded = todaySubmissions.filter(\.needsGrading)
        let grading = todaySubmissions.filter(\.isGrading).count
        if !ungraded.isEmpty {
            HStack(spacing: 10) {
                Image(systemName: "sparkles")
                    .foregroundStyle(Theme.warning)
                Text("还有 \(ungraded.count) 份作业未批改")
                    .font(.subheadline)
                Spacer()
                Button("AI 批改") {
                    AnalysisCoordinator.shared.enqueueAll(ungraded)
                }
                .font(.subheadline.bold())
                .buttonStyle(.borderedProminent)
                .tint(Theme.warning)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(Theme.warning.opacity(0.12), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        } else if grading > 0 {
            HStack(spacing: 10) {
                ProgressView()
                Text("AI 正在批改 \(grading) 份作业…")
                    .font(.subheadline)
                Spacer()
            }
            .padding(12)
            .background(Theme.info.opacity(0.12), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
    }

    // MARK: - 今天的作业

    private var todayList: some View {
        let subs = todaySubmissions
        return VStack(alignment: .leading, spacing: 0) {
            CardHeader(title: "今天已录入") {
                Text("\(subs.count) 份")
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)

            if subs.isEmpty {
                Text("还没有录入作业，点上面的按钮开始连拍。")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 14)
                    .padding(.bottom, 14)
            }
            ForEach(subs) { sub in
                Divider().padding(.leading, 66)
                NavigationLink(value: sub) {
                    TodayRow(submission: sub)
                }
                .buttonStyle(.plain)
            }
        }
        .cardBackground()
    }

    // MARK: - 本次作业设置

    private var assignmentSheet: some View {
        NavigationStack {
            Form {
                Section("科目") {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(AppConfig.quickSubjects, id: \.self) { name in
                                Button {
                                    subject = name
                                } label: {
                                    Text(name)
                                        .font(.subheadline.weight(subject == name ? .bold : .regular))
                                        .foregroundStyle(subject == name ? Color.white : Theme.accentText)
                                        .padding(.horizontal, 14)
                                        .padding(.vertical, 7)
                                        .background(subject == name ? Theme.accent : XueQingTheme.chipBackground, in: Capsule())
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                    TextField("其他科目", text: $subject)
                }
                Section {
                    TextField("作业名（可选，默认「\(Date.now.dayLabel)作业」）", text: $title)
                } footer: {
                    Text("连拍时每份作业都会记上这个科目和作业名。")
                }
            }
            .navigationTitle("本次作业")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") { showingSettings = false }
                }
            }
        }
        .presentationDetents([.medium])
    }
}

private struct TodayRow: View {
    let submission: Submission

    var body: some View {
        HStack(spacing: 12) {
            SubmissionThumbnail(fileName: submission.imageFileNames.first)
            VStack(alignment: .leading, spacing: 3) {
                Text(submission.student?.name ?? "未知学生")
                    .font(.body.weight(.medium))
                Text("\(submission.subject) · \(submission.imageFileNames.count) 页 · \(submission.date.timeLabel)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 4) {
                if submission.status == .done, submission.totalCount > 0 {
                    Text("\(submission.correctCount)/\(submission.totalCount)")
                        .font(.headline.monospacedDigit())
                }
                StatusBadge(status: submission.status)
            }
            Image(systemName: "chevron.right")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.tertiary)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .contentShape(Rectangle())
    }
}
