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
                    HStack(spacing: 8) {
                        Text(Date.now.dayWithWeekday)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                        SpectrumMiniBars()
                            .scaleEffect(0.8, anchor: .leading)
                    }
                    .padding(.top, -8)

                    if selectedClass != nil {
                        heroCard
                        ungradedBanner
                        todayList
                    }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 24)
            }
            .background(Theme.background)
            .navigationTitle("今日")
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
        let subs = todaySubmissions
        let graded = subs.filter { $0.status == .done }
        let wrong = graded.reduce(0) { $0 + max($1.totalCount - $1.correctCount, 0) }
        let peak = Double(max(subs.count, graded.count, wrong, 1))
        return StarryHeroCard {
          VStack(alignment: .leading, spacing: 14) {
            Button {
                showingSettings = true
            } label: {
                HStack(spacing: 8) {
                    heroChip(subject.trimmed.isEmpty ? "未设科目" : subject.trimmed)
                    heroChip(effectiveTitle)
                    Image(systemName: "pencil")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Color(hex: 0xC7D2FE))
                }
            }
            .buttonStyle(.plain)
            .accessibilityLabel("修改科目和作业名")

            HStack(alignment: .bottom) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("按名单连拍")
                        .font(.subheadline)
                        .foregroundStyle(Color(hex: 0xCBD5E1))
                    HStack(alignment: .firstTextBaseline, spacing: 2) {
                        Text("\(done)")
                            .font(.system(size: 40, weight: .black).monospacedDigit())
                        Text("/ \(total) 人")
                            .font(.title3.weight(.semibold))
                            .foregroundStyle(Color(hex: 0x94A3B8))
                    }
                }
                Spacer(minLength: 8)
                HStack(alignment: .bottom, spacing: 2) {
                    TrioBar(value: subs.count, label: "已拍", gradient: Theme.skyGradient, ratio: Double(subs.count) / peak)
                    TrioBar(value: graded.count, label: "已批改", gradient: Theme.indigoGradient, ratio: Double(graded.count) / peak)
                    TrioBar(value: wrong, label: "错题", gradient: Theme.coralGradient, ratio: Double(wrong) / peak)
                }
            }

            Button {
                batchStart = nextIndex ?? 0
                showingBatch = true
            } label: {
                GradientButtonLabel {
                    Label(heroButtonTitle, systemImage: "camera")
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
            }
            .buttonStyle(.plain)
            .disabled(students.isEmpty)
            .opacity(students.isEmpty ? 0.5 : 1)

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
            .foregroundStyle(Color(hex: 0xE0E7FF))
            .background(Color(hex: 0x818CF8, alpha: 0.22), in: Capsule())
    }

    @ViewBuilder
    private var ungradedBanner: some View {
        let ungraded = todaySubmissions.filter(\.needsGrading)
        let grading = todaySubmissions.filter(\.isGrading).count
        if !ungraded.isEmpty {
            HStack(spacing: 10) {
                AIStar(size: 20)
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(ungraded.count) 份作业等待批改")
                        .font(.subheadline.weight(.bold))
                    Text("AI 会在照片上圈出错题")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button {
                    AnalysisCoordinator.shared.enqueueAll(ungraded)
                } label: {
                    Text("AI 批改")
                        .font(.subheadline.weight(.heavy))
                        .foregroundStyle(Color(hex: 0x1C1917))
                        .padding(.horizontal, 14)
                        .padding(.vertical, 9)
                        .background(XueQingTheme.starlightGold, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
                .buttonStyle(.plain)
            }
            .card(padding: 12)
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .stroke(XueQingTheme.starlightGold.opacity(0.45), lineWidth: 1)
            )
        } else if grading > 0 {
            HStack(spacing: 10) {
                ProgressView()
                Text("AI 正在批改 \(grading) 份作业…")
                    .font(.subheadline)
                Spacer()
            }
            .padding(12)
            .background(Theme.indigo.opacity(0.14), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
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

    private var wrongCount: Int {
        submission.status == .done ? max(submission.totalCount - submission.correctCount, 0) : 0
    }

    var body: some View {
        HStack(spacing: 12) {
            SubmissionThumbnail(fileName: submission.imageFileNames.first)
                .overlay(alignment: .bottom) {
                    if wrongCount > 0 {
                        Ellipse()
                            .stroke(XueQingTheme.crimsonRed, lineWidth: 2)
                            .frame(width: 28, height: 11)
                            .padding(.bottom, 9)
                    }
                }
            VStack(alignment: .leading, spacing: 3) {
                Text(submission.student?.name ?? "未知学生")
                    .font(.body.weight(.medium))
                Text("\(submission.imageFileNames.count) 页 · \(submission.date.timeLabel)" + (wrongCount > 0 ? " · 错 \(wrongCount) 题" : ""))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 4) {
                if submission.status == .done, submission.totalCount > 0 {
                    Text("\(submission.correctCount)/\(submission.totalCount)")
                        .font(.headline.weight(.black).monospacedDigit())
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
