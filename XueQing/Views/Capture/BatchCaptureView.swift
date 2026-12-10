import SwiftUI
import SwiftData
import PhotosUI

/// 按名单连拍：深色全屏，一次处理一位学生，保存后自动跳到下一位。
struct BatchCaptureView: View {
    let students: [Student]
    let subject: String
    let title: String
    var startIndex = 0
    /// 进入前今天已经拍过的学生
    var alreadyCaptured: Set<PersistentIdentifier> = []

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context

    @State private var index = 0
    @State private var showingScanner = false
    @State private var photoItems: [PhotosPickerItem] = []
    @State private var capturedIDs: Set<PersistentIdentifier> = []
    @State private var skippedIDs: Set<PersistentIdentifier> = []
    @State private var savedCount = 0
    @State private var errorText: String?

    // 连拍固定用「暗夜星卷」深色
    private let bg = XueQingTheme.starryDeep
    private let panel = XueQingTheme.starryNavy
    private let blue = Color(hex: 0x6366F1)
    private let dim = Color(hex: 0xA5B4CB)

    private var current: Student? {
        students.indices.contains(index) ? students[index] : nil
    }

    var body: some View {
        ZStack {
            bg.ignoresSafeArea()
            VStack(spacing: 18) {
                topBar
                if let student = current {
                    progress
                    avatarStrip
                    nameCard(student)
                    controls
                } else {
                    finished
                }
            }
            .padding(.horizontal, 18)
            .padding(.top, 8)
            .padding(.bottom, 12)
        }
        .foregroundStyle(.white)
        .preferredColorScheme(.dark)
        .onAppear {
            capturedIDs = alreadyCaptured
            index = min(max(startIndex, 0), students.count)
        }
        .fullScreenCover(isPresented: $showingScanner) {
            DocumentScanner(
                onFinish: { images in
                    showingScanner = false
                    save(images)
                },
                onCancel: { showingScanner = false }
            )
            .ignoresSafeArea()
        }
        .onChange(of: photoItems) { _, items in
            guard !items.isEmpty else { return }
            Task {
                var images: [UIImage] = []
                for item in items {
                    if let data = try? await item.loadTransferable(type: Data.self),
                       let image = UIImage(data: data) {
                        images.append(image)
                    }
                }
                photoItems = []
                save(images)
            }
        }
        .errorAlert($errorText)
    }

    // MARK: - 顶部

    private var topBar: some View {
        HStack {
            Button("结束") { dismiss() }
                .font(.subheadline)
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .background(panel, in: Capsule())
            Spacer()
            Text("\(subject) · \(title)")
                .font(.subheadline)
                .foregroundStyle(dim)
                .lineLimit(1)
            Spacer()
            Menu {
                Button("上一位", systemImage: "chevron.left") { index = max(0, index - 1) }
                    .disabled(index == 0)
                Button("回到第一位", systemImage: "arrow.uturn.backward") { index = 0 }
            } label: {
                Image(systemName: "ellipsis")
                    .frame(width: 36, height: 36)
                    .background(panel, in: Circle())
            }
            .accessibilityLabel("更多")
        }
        .buttonStyle(.plain)
    }

    private var progress: some View {
        VStack(spacing: 8) {
            HStack {
                Text("进度 \(index + 1) / \(students.count)")
                Spacer()
                Text("已拍 \(capturedIDs.count) · 跳过 \(skippedIDs.count)")
            }
            .font(.footnote)
            .foregroundStyle(dim)
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(panel)
                    Capsule().fill(XueQingTheme.progressSpectrumGradient)
                        .frame(width: geo.size.width * CGFloat(capturedIDs.count) / CGFloat(max(students.count, 1)))
                }
            }
            .frame(height: 6)
        }
    }

    // MARK: - 学生头像条

    private var avatarStrip: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(Array(students.enumerated()), id: \.offset) { i, student in
                        Button {
                            index = i
                        } label: {
                            avatar(student, isCurrent: i == index)
                        }
                        .buttonStyle(.plain)
                        .id(i)
                    }
                }
                .padding(.vertical, 2)
            }
            .onAppear { proxy.scrollTo(index, anchor: .center) }
            .onChange(of: index) { _, i in
                withAnimation { proxy.scrollTo(i, anchor: .center) }
            }
        }
    }

    private func avatar(_ student: Student, isCurrent: Bool) -> some View {
        let id = student.persistentModelID
        let captured = capturedIDs.contains(id)
        let skipped = skippedIDs.contains(id)
        return VStack(spacing: 4) {
            ZStack {
                Circle().fill(isCurrent ? blue : captured ? Color.green.opacity(0.22) : skipped ? Color.orange.opacity(0.22) : panel)
                if captured && !isCurrent {
                    Image(systemName: "checkmark")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(Color(red: 0.43, green: 0.91, blue: 0.63))
                } else if skipped && !isCurrent {
                    Text("跳").font(.system(size: 14, weight: .bold)).foregroundStyle(.orange)
                } else {
                    Text(String(student.name.prefix(1)))
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(isCurrent ? .white : dim)
                }
            }
            .frame(width: 40, height: 40)
            .overlay(Circle().stroke(.white, lineWidth: isCurrent ? 2 : 0))
            Text(student.name)
                .font(.caption2.weight(isCurrent ? .bold : .regular))
                .foregroundStyle(isCurrent ? .white : dim)
                .lineLimit(1)
        }
        .frame(width: 48)
    }

    // MARK: - 当前学生

    private func nameCard(_ student: Student) -> some View {
        VStack(spacing: 10) {
            Text("现在拍")
                .font(.subheadline)
                .foregroundStyle(dim)
            Text(student.name)
                .font(.system(size: 60, weight: .bold))
                .tracking(4)
                .lineLimit(1)
                .minimumScaleFactor(0.4)
            Text("第 \(index + 1) 位")
                .font(.subheadline)
                .foregroundStyle(dim)
            if capturedIDs.contains(student.persistentModelID) {
                Label("今天已拍过，再拍会新增一份", systemImage: "checkmark.circle.fill")
                    .font(.footnote)
                    .foregroundStyle(.green)
            } else {
                Text("支持一次扫描多页，自动裁边去阴影")
                    .font(.footnote)
                    .foregroundStyle(dim)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(panel, in: Capsule())
                    .padding(.top, 8)
            }
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .fill(Color.white.opacity(0.04))
                .overlay(
                    RoundedRectangle(cornerRadius: 24, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.18), style: StrokeStyle(lineWidth: 1, dash: [5, 4]))
                )
        )
    }

    // MARK: - 底部按钮

    private var controls: some View {
        HStack(alignment: .top) {
            PhotosPicker(selection: $photoItems, maxSelectionCount: 10, matching: .images) {
                sideButton("相册", systemImage: "photo")
            }
            .buttonStyle(.plain)

            Spacer()

            Button {
                showingScanner = true
            } label: {
                VStack(spacing: 6) {
                    ZStack {
                        Circle().strokeBorder(.white, lineWidth: 4)
                        Circle().fill(blue).padding(9)
                        Image(systemName: "doc.viewfinder")
                            .font(.system(size: 28, weight: .semibold))
                    }
                    .frame(width: 84, height: 84)
                    Text("扫描").font(.footnote)
                }
            }
            .buttonStyle(.plain)
            .disabled(!DocumentScanner.isSupported)
            .opacity(DocumentScanner.isSupported ? 1 : 0.4)
            .accessibilityLabel("扫描作业")

            Spacer()

            Button {
                skipCurrent()
            } label: {
                sideButton("跳过", systemImage: "forward")
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 8)
    }

    private func sideButton(_ text: String, systemImage: String) -> some View {
        VStack(spacing: 6) {
            Image(systemName: systemImage)
                .font(.system(size: 22))
                .frame(width: 52, height: 52)
                .background(panel, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            Text(text).font(.footnote)
        }
        .frame(width: 72)
        .padding(.top, 16)
    }

    // MARK: - 完成

    private var finished: some View {
        VStack(spacing: 16) {
            Spacer()
            Image(systemName: "checkmark.seal.fill")
                .font(.system(size: 64))
                .foregroundStyle(.green)
            Text("名单拍完了")
                .font(.title.bold())
            Text(AppConfig.autoAnalyze
                 ? "本次录入 \(savedCount) 份，正在后台 AI 批改。"
                 : "本次录入 \(savedCount) 份，已保存。需要时在「今日」点「AI 批改」。")
                .font(.subheadline)
                .foregroundStyle(dim)
                .multilineTextAlignment(.center)
            if !skippedIDs.isEmpty {
                Button("补拍跳过的 \(skippedIDs.count) 位") {
                    if let i = students.firstIndex(where: { skippedIDs.contains($0.persistentModelID) }) {
                        index = i
                    }
                }
                .foregroundStyle(blue)
            }
            Spacer()
            Button {
                dismiss()
            } label: {
                Text("完成")
                    .font(.headline)
                    .frame(maxWidth: .infinity, minHeight: 50)
                    .background(blue, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            }
            .buttonStyle(.plain)
        }
    }

    // MARK: - 动作

    private func skipCurrent() {
        guard let student = current else { return }
        if !capturedIDs.contains(student.persistentModelID) {
            skippedIDs.insert(student.persistentModelID)
        }
        advance()
    }

    /// 跳到下一位；已经到最后时进入完成页
    private func advance() {
        index += 1
    }

    private func save(_ images: [UIImage]) {
        guard let student = current, !images.isEmpty else { return }
        do {
            let names = try images.map { try ImageStore.save($0) }
            let submission = Submission(subject: subject, title: title)
            context.insert(submission)
            submission.student = student
            submission.imageFileNames = names
            try context.save()
            capturedIDs.insert(student.persistentModelID)
            skippedIDs.remove(student.persistentModelID)
            savedCount += 1
            if AppConfig.autoAnalyze {
                AnalysisCoordinator.shared.enqueue(submission)
            }
            advance()
        } catch {
            errorText = error.localizedDescription
        }
    }
}
