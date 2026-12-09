import SwiftUI
import SwiftData
import PhotosUI

/// 按名单连拍（深空聚光舞台模式）：顶部三色光谱进度条 + 聚光大字学生名片 + 极简扁平线性操作按钮。
struct BatchCaptureView: View {
    let students: [Student]
    let subject: String
    let title: String

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context

    @State private var index = 0
    @State private var showingScanner = false
    @State private var photoItems: [PhotosPickerItem] = []
    @State private var capturedIDs: Set<PersistentIdentifier> = []
    @State private var errorText: String?

    private var current: Student? {
        students.indices.contains(index) ? students[index] : nil
    }

    private var nextStudent: Student? {
        students.indices.contains(index + 1) ? students[index + 1] : nil
    }

    private var progress: Double {
        guard !students.isEmpty else { return 0 }
        return min(max(Double(index + 1) / Double(students.count), 0.05), 1.0)
    }

    var body: some View {
        ZStack {
            XueQingTheme.starryDeep.ignoresSafeArea()

            VStack(spacing: 16) {
                // 顶栏
                HStack {
                    Text("\(subject) · \(title)")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(Color(hex: 0xE2E8F0))
                        .lineLimit(1)
                    Spacer()
                    Button {
                        dismiss()
                    } label: {
                        Text("结束")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 6)
                            .background(Color.white.opacity(0.12), in: Capsule())
                    }
                    .buttonStyle(.plain)
                }

                if let student = current {
                    // 班级连拍进度条
                    VStack(spacing: 6) {
                        HStack {
                            Text("班级连拍进度")
                                .font(.caption)
                                .foregroundStyle(Color(hex: 0x94A3B8))
                            Spacer()
                            Text("\(index + 1) / \(students.count)")
                                .font(.caption.monospacedDigit().weight(.bold))
                                .foregroundStyle(Color(hex: 0xCBD5E1))
                        }
                        GeometryReader { geo in
                            ZStack(alignment: .leading) {
                                Capsule().fill(Color(hex: 0x1E293B))
                                Capsule()
                                    .fill(XueQingTheme.progressSpectrumGradient)
                                    .frame(width: geo.size.width * progress)
                            }
                        }
                        .frame(height: 6)
                    }

                    Spacer()

                    // 聚光学生名片
                    StarryHeroCard(cornerRadius: 28, padding: 34) {
                        VStack(spacing: 14) {
                            let already = capturedIDs.contains(student.persistentModelID)
                            HStack(spacing: 6) {
                                Circle()
                                    .fill(Color(hex: 0x34D399))
                                    .frame(width: 7, height: 7)
                                Text(already ? "已拍过，再拍会新增一份" : "当前待拍学生")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(Color(hex: 0x6EE7B7))
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 5)
                            .background(Color(hex: 0x10B981, alpha: 0.18), in: Capsule())

                            Text(student.name)
                                .font(.system(size: 50, weight: .black))
                                .foregroundStyle(.white)
                                .multilineTextAlignment(.center)
                                .padding(.vertical, 6)

                            Text(nextStudent.map { "拍完自动切至下一位：\($0.name)" } ?? "本班最后一位学生")
                                .font(.caption)
                                .foregroundStyle(Color(hex: 0x94A3B8))
                        }
                        .frame(maxWidth: .infinity)
                    }

                    Spacer()

                    // 底部极简扁平线性操作按钮区
                    VStack(spacing: 10) {
                        Button {
                            showingScanner = true
                        } label: {
                            HStack(spacing: 8) {
                                Image(systemName: "viewfinder")
                                    .font(.body.weight(.semibold))
                                Text("扫描作业（自动裁边 / 多页）")
                                    .font(.subheadline.weight(.bold))
                            }
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 14)
                            .background(
                                DocumentScanner.isSupported
                                    ? AnyShapeStyle(XueQingTheme.primaryActionGradient)
                                    : AnyShapeStyle(Color.white.opacity(0.18)),
                                in: RoundedRectangle(cornerRadius: 16, style: .continuous)
                            )
                        }
                        .buttonStyle(.plain)
                        .disabled(!DocumentScanner.isSupported)

                        PhotosPicker(selection: $photoItems, maxSelectionCount: 10, matching: .images) {
                            HStack(spacing: 8) {
                                Image(systemName: "photo")
                                    .font(.subheadline.weight(.semibold))
                                    .environment(\.symbolVariants, .none)
                                Text("从相册选择（最多 10 页）")
                                    .font(.subheadline.weight(.semibold))
                            }
                            .foregroundStyle(Color(hex: 0xE2E8F0))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 13)
                            .background(Color(hex: 0x1E293B), in: RoundedRectangle(cornerRadius: 15, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 15, style: .continuous)
                                    .stroke(Color(hex: 0x334155), lineWidth: 1)
                            )
                        }

                        HStack {
                            Button("← 上一位") { index -= 1 }
                                .foregroundStyle(index > 0 ? Color(hex: 0x94A3B8) : Color(hex: 0x475569))
                                .disabled(index == 0)
                            Spacer()
                            Button("跳过此学生 →") { index += 1 }
                                .foregroundStyle(Color(hex: 0xA5B4FC))
                                .fontWeight(.semibold)
                        }
                        .font(.caption)
                        .padding(.top, 6)
                        .padding(.horizontal, 4)
                    }
                } else {
                    Spacer()
                    StarryHeroCard(cornerRadius: 28, padding: 30) {
                        VStack(spacing: 14) {
                            Image(systemName: "sparkles")
                                .font(.title)
                                .foregroundStyle(Color(hex: 0x34D399))
                                .frame(width: 56, height: 56)
                                .background(Color(hex: 0x10B981, alpha: 0.18), in: Circle())
                            Text("全部完成")
                                .font(.title2.weight(.heavy))
                                .foregroundStyle(.white)
                            Text(
                                AppConfig.autoAnalyze
                                    ? "本次共录入 \(capturedIDs.count) 份，正在后台 AI 批改队列中处理"
                                    : "本次共录入 \(capturedIDs.count) 份照片并已保存，需要时可在列表点「AI 批改」"
                            )
                            .font(.subheadline)
                            .foregroundStyle(Color(hex: 0xCBD5E1))
                            .multilineTextAlignment(.center)

                            Button {
                                dismiss()
                            } label: {
                                Text("返回拍作业主页")
                                    .font(.subheadline.weight(.bold))
                                    .foregroundStyle(.white)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 13)
                                    .background(XueQingTheme.primaryActionGradient, in: RoundedRectangle(cornerRadius: 15, style: .continuous))
                            }
                            .buttonStyle(.plain)
                            .padding(.top, 6)
                        }
                        .frame(maxWidth: .infinity)
                    }
                    Spacer()
                }
            }
            .padding(20)
        }
        .preferredColorScheme(.dark)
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
            if AppConfig.autoAnalyze {
                AnalysisCoordinator.shared.enqueue(submission)
            }
            index += 1
        } catch {
            errorText = error.localizedDescription
        }
    }
}
