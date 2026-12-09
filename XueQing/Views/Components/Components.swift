import SwiftUI

/// 图标同款「暗夜星卷」深空渐变卡片（含右上角星云柔光光晕）
struct StarryHeroCard<Content: View>: View {
    var cornerRadius: CGFloat = 24
    var padding: CGFloat = 18
    @ViewBuilder var content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            content()
        }
        .padding(padding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            ZStack {
                XueQingTheme.starryHeroGradient
                RadialGradient(
                    colors: [Color(hex: 0x6366F1, alpha: 0.35), .clear],
                    center: UnitPoint(x: 0.82, y: 0.18),
                    startRadius: 8,
                    endRadius: 220
                )
            }
        )
        .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .stroke(Color(hex: 0x818CF8, alpha: 0.28), lineWidth: 1)
        )
        .shadow(color: Color(hex: 0x0F172A, alpha: 0.22), radius: 14, x: 0, y: 8)
    }
}

/// 主题自适应标准圆角卡片
struct XueQingCard<Content: View>: View {
    var cornerRadius: CGFloat = 20
    var padding: CGFloat = 16
    @ViewBuilder var content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            content()
        }
        .padding(padding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(XueQingTheme.cardBackground)
        .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .stroke(XueQingTheme.subtleBorder, lineWidth: 1)
        )
    }
}

/// 图标同款右上角三阶上升彩柱微标
struct SpectrumMiniBars: View {
    var body: some View {
        HStack(alignment: .bottom, spacing: 4) {
            Capsule()
                .fill(LinearGradient(colors: [XueQingTheme.barSkyStart, XueQingTheme.barSkyEnd], startPoint: .top, endPoint: .bottom))
                .frame(width: 5, height: 10)
            Capsule()
                .fill(LinearGradient(colors: [XueQingTheme.barIndigoStart, XueQingTheme.barIndigoEnd], startPoint: .top, endPoint: .bottom))
                .frame(width: 5, height: 14)
            Capsule()
                .fill(LinearGradient(colors: [XueQingTheme.barCoralStart, XueQingTheme.barCoralEnd], startPoint: .top, endPoint: .bottom))
                .frame(width: 5, height: 20)
        }
        .frame(height: 20, alignment: .bottom)
    }
}

/// 三阶光谱色姓氏圆角头像
struct StudentAvatar: View {
    let name: String
    var size: CGFloat = 38

    private var initial: String {
        let trimmed = name.trimmed
        return trimmed.first.map { String($0) } ?? "生"
    }

    var body: some View {
        Text(initial)
            .font(.system(size: size * 0.38, weight: .heavy))
            .foregroundStyle(.white)
            .frame(width: size, height: size)
            .background(XueQingTheme.avatarGradient(for: name))
            .clipShape(RoundedRectangle(cornerRadius: size * 0.32, style: .continuous))
    }
}

/// 批改状态胶囊徽标
struct StatusBadge: View {
    let status: AnalysisStatus

    var body: some View {
        HStack(spacing: 4) {
            if status == .analyzing {
                ProgressView()
                    .controlSize(.mini)
                    .tint(color)
            }
            Text(status.label)
        }
        .font(.caption.weight(.semibold))
        .padding(.horizontal, 10)
        .padding(.vertical, 4)
        .background(color.opacity(0.16), in: Capsule())
        .foregroundStyle(color)
    }

    private var color: Color {
        switch status {
        case .unanalyzed: XueQingTheme.starlightAmber
        case .pending: Color(hex: 0x94A3B8)
        case .analyzing: Color(hex: 0x3B82F6)
        case .done: XueQingTheme.emeraldGreen
        case .failed: XueQingTheme.barCoralEnd
        }
    }
}

/// 作业提交列表行（带姓氏彩色头像、页数与核对标记）
struct SubmissionRow: View {
    let submission: Submission
    var showStudent = false

    var body: some View {
        HStack(spacing: 11) {
            if showStudent {
                StudentAvatar(name: submission.student?.name ?? "生", size: 36)
            }

            VStack(alignment: .leading, spacing: 3) {
                Text(showStudent ? (submission.student?.name ?? "未知学生") : "\(submission.subject) · \(submission.title)")
                    .font(.body.weight(.bold))
                    .foregroundStyle(XueQingTheme.textPrimary)
                Text(
                    showStudent
                        ? "\(submission.subject) · \(submission.title) · \(submission.imageFileNames.count)页"
                        : "\(submission.date.shortLabel) · \(submission.imageFileNames.count)页"
                )
                .font(.caption)
                .foregroundStyle(XueQingTheme.textSecondary)
            }

            Spacer()

            if submission.status == .done {
                VStack(alignment: .trailing, spacing: 2) {
                    Text("\(submission.correctCount)/\(submission.totalCount)")
                        .font(.callout.monospacedDigit().weight(.heavy))
                        .foregroundStyle(XueQingTheme.textPrimary)
                    if submission.reviewed {
                        Text("✓ 已核对")
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(XueQingTheme.emeraldGreen)
                    }
                }
            } else {
                StatusBadge(status: submission.status)
            }
        }
    }
}

/// 周报内容视图（兼顾屏幕预览与白底 PDF 分享渲染）
struct ReportContentView: View {
    let report: WeeklyReport

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            StarryHeroCard {
                HStack(alignment: .center) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("\(report.student?.name ?? "学生") · 学情周报")
                            .font(.title3.weight(.heavy))
                            .foregroundStyle(.white)
                        Text(Week.label(report.weekStart))
                            .font(.caption)
                            .foregroundStyle(Color(hex: 0xC7D2FE))
                    }
                    Spacer()
                    SpectrumMiniBars()
                }
                .padding(.bottom, 14)

                HStack(spacing: 10) {
                    StatTile(title: "作业次数", value: "\(report.submissionCount) 份", darkTranslucent: true)
                    StatTile(
                        title: "平均正确率",
                        value: String(format: "%.0f%%", report.accuracy * 100),
                        darkTranslucent: true,
                        highlightColor: XueQingTheme.starlightGold
                    )
                }

                if !report.statsText.isEmpty {
                    Text(report.statsText)
                        .font(.caption)
                        .foregroundStyle(Color(hex: 0xE2E8F0))
                        .padding(.top, 12)
                        .lineSpacing(4)
                }
            }

            Text(report.content)
                .font(.body)
                .lineSpacing(6)
                .foregroundStyle(XueQingTheme.textPrimary)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(16)
                .background(XueQingTheme.cardBackground)
                .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .stroke(XueQingTheme.subtleBorder, lineWidth: 1)
                )
        }
    }
}

/// 统计指标卡片
struct StatTile: View {
    let title: String
    let value: String
    var darkTranslucent: Bool = false
    var highlightColor: Color? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.caption)
                .foregroundStyle(darkTranslucent ? Color(hex: 0xCBD5E1) : XueQingTheme.textSecondary)
            Text(value)
                .font(.title3.weight(.black).monospacedDigit())
                .foregroundStyle(highlightColor ?? (darkTranslucent ? .white : XueQingTheme.textPrimary))
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            darkTranslucent ? Color.white.opacity(0.10) : XueQingTheme.cardAltBackground,
            in: RoundedRectangle(cornerRadius: 14, style: .continuous)
        )
    }
}

extension View {
    /// 绑定一个可选的错误文字，有值时弹出提示
    func errorAlert(_ text: Binding<String?>) -> some View {
        alert(
            "出错了",
            isPresented: Binding(
                get: { text.wrappedValue != nil },
                set: { if !$0 { text.wrappedValue = nil } }
            )
        ) {
            Button("好", role: .cancel) {}
        } message: {
            Text(text.wrappedValue ?? "")
        }
    }
}
