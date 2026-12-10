import SwiftUI
import SwiftData

// MARK: - 语义色（取自「暗夜星卷」色板，见 Theme.swift 的 XueQingTheme）

/// 页面布局用的语义色：底色、卡片、主色和状态色（未批改琥珀、已批改翠绿、错题珊瑚红）。
/// 每种颜色都有浅色（星云浅境）和深色（暗夜星卷）版本，文字对比度足够。
enum Theme {
    /// 主色：按钮填充（配白字）、进度条
    static let accent = Color.adaptive(light: 0x4F46E5, dark: 0x6366F1)
    /// 主色文字：链接、浅底上的强调字
    static let accentText = XueQingTheme.chipForeground
    static let background = XueQingTheme.pageBackground
    static let card = XueQingTheme.cardBackground
    static let border = XueQingTheme.subtleBorder

    static let success = Color.adaptive(light: 0x047857, dark: 0x34D399)
    static let warning = Color.adaptive(light: 0xB45309, dark: 0xFBBF24)
    static let danger = Color.adaptive(light: 0xE11D48, dark: 0xFB7185)
    static let info = Color.adaptive(light: 0x2563EB, dark: 0x93C5FD)
    static let neutral = XueQingTheme.textSecondary

    /// 错误类型的色块：按设置里的顺序取色，不在列表里的用灰色
    static func color(forErrorType type: String) -> Color {
        let palette: [Color] = [
            danger, info, Color.adaptive(light: 0x7C3AED, dark: 0xC4B5FD), warning,
            Color.adaptive(light: 0x0369A1, dark: 0x7DD3FC), Color.adaptive(light: 0xBE185D, dark: 0xF9A8D4),
        ]
        guard let i = AppConfig.errorTypes.firstIndex(of: type) else { return neutral }
        return palette[i % palette.count]
    }
}

// MARK: - 卡片

extension View {
    /// 白色圆角卡片
    func card(padding: CGFloat = 14, radius: CGFloat = 16) -> some View {
        self
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.card, in: RoundedRectangle(cornerRadius: radius, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .stroke(Theme.border, lineWidth: 1)
            )
    }

    /// 和 card() 一样的底色和描边，但不加内边距（用于里面有分隔线的列表卡片）
    func cardBackground(radius: CGFloat = 16) -> some View {
        self
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.card, in: RoundedRectangle(cornerRadius: radius, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .stroke(Theme.border, lineWidth: 1)
            )
    }
}

/// 胶囊标签
struct Chip: View {
    let text: String
    var color: Color = Theme.neutral
    var systemImage: String?

    var body: some View {
        HStack(spacing: 3) {
            if let systemImage {
                Image(systemName: systemImage)
            }
            Text(text)
        }
        .font(.caption.weight(.medium))
        .lineLimit(1)
        .padding(.horizontal, 9)
        .padding(.vertical, 3)
        .foregroundStyle(color)
        .background(color.opacity(0.14), in: Capsule())
    }
}

/// 数字小卡片
struct MetricTile: View {
    let title: String
    let value: String
    var tint: Color = .primary
    var footnote: String?
    var footnoteColor: Color = Theme.neutral

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)
            Text(value)
                .font(.title2.bold().monospacedDigit())
                .foregroundStyle(tint)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            if let footnote {
                Text(footnote)
                    .font(.caption)
                    .foregroundStyle(footnoteColor)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
        }
        .card(padding: 12, radius: 14)
    }
}

/// 卡片里的小标题行
struct CardHeader<Trailing: View>: View {
    let title: String
    @ViewBuilder var trailing: Trailing

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title).font(.headline)
            Spacer()
            trailing
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
    }
}

extension CardHeader where Trailing == EmptyView {
    init(title: String) {
        self.init(title: title) { EmptyView() }
    }
}

/// 最近几次正确率的小柱状图（值 0–1，最后一根高亮）
struct MiniBars: View {
    let values: [Double]
    var tint: Color = Theme.accent

    var body: some View {
        HStack(alignment: .bottom, spacing: 3) {
            ForEach(Array(values.enumerated()), id: \.offset) { i, v in
                RoundedRectangle(cornerRadius: 2)
                    .fill(i == values.count - 1 ? tint : tint.opacity(0.4))
                    .frame(width: 5, height: max(3, 22 * v))
            }
        }
        .frame(height: 22, alignment: .bottom)
        .accessibilityHidden(true)
    }
}

/// 横向条形
struct BarRow: View {
    let label: String
    let count: Int
    let maxCount: Int
    var tint: Color = Theme.accent

    var body: some View {
        HStack(spacing: 8) {
            Text(label)
                .font(.subheadline)
                .frame(width: 76, alignment: .leading)
                .lineLimit(1)
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color(uiColor: .tertiarySystemFill))
                    Capsule().fill(tint)
                        .frame(width: geo.size.width * CGFloat(count) / CGFloat(max(maxCount, 1)))
                }
            }
            .frame(height: 10)
            Text("\(count)")
                .font(.subheadline.monospacedDigit())
                .frame(width: 32, alignment: .trailing)
        }
    }
}

/// 作业照片缩略图（后台加载）
struct SubmissionThumbnail: View {
    let fileName: String?
    var size = CGSize(width: 40, height: 48)

    @State private var image: UIImage?

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(Color(uiColor: .tertiarySystemFill))
            if let image {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
            } else {
                Image(systemName: "doc.text")
                    .foregroundStyle(.secondary)
            }
        }
        .frame(width: size.width, height: size.height)
        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        .task(id: fileName) {
            guard let fileName else { return }
            let target = CGSize(width: size.width * 3, height: size.height * 3)
            image = await Task.detached(priority: .utility) {
                ImageStore.load(fileName)?.preparingThumbnail(of: target)
            }.value
        }
    }
}

// MARK: - 班级选择（三个页面共用同一个当前班级）

enum SelectedClass {
    static let key = "ui.selectedClassName"

    static func resolve(_ classes: [ClassGroup], name: String) -> ClassGroup? {
        classes.first { $0.name == name } ?? classes.first
    }
}

/// 顶部的班级切换菜单
struct ClassMenu: View {
    let classes: [ClassGroup]
    @Binding var selectedName: String

    var body: some View {
        Menu {
            ForEach(classes) { group in
                Button {
                    selectedName = group.name
                } label: {
                    if group.name == SelectedClass.resolve(classes, name: selectedName)?.name {
                        Label(group.name, systemImage: "checkmark")
                    } else {
                        Text(group.name)
                    }
                }
            }
        } label: {
            HStack(spacing: 4) {
                Text(SelectedClass.resolve(classes, name: selectedName)?.name ?? "选择班级")
                Image(systemName: "chevron.down").font(.caption2.weight(.bold))
            }
            .font(.subheadline)
        }
        .disabled(classes.isEmpty)
    }
}

// MARK: - 学生的统计小工具

extension Student {
    /// 已批改且有题数的作业，按时间先后
    var gradedSubmissions: [Submission] {
        submissions
            .filter { $0.status == .done && $0.totalCount > 0 }
            .sorted { $0.date < $1.date }
    }

    /// 最近 n 次正确率
    func recentAccuracies(_ n: Int = 5) -> [Double] {
        gradedSubmissions.suffix(n).compactMap(\.accuracy)
    }

    var todaySubmissions: [Submission] {
        submissions.filter { Calendar.current.isDateInToday($0.date) }
    }

    /// 需要关注：最近 3 次正确率连续下降，或本周正确率低于 60%
    var needsAttention: Bool {
        let recent = recentAccuracies(3)
        if recent.count == 3, recent[0] > recent[1], recent[1] > recent[2] { return true }
        let week = ReportGenerator.stats(ReportGenerator.submissions(of: self, weekStart: Week.start(of: .now)))
        if let acc = week.accuracy, acc < 0.6 { return true }
        return false
    }
}

extension Week {
    /// 第几周（ISO 周序号）
    static func number(_ weekStart: Date) -> Int {
        calendar.component(.weekOfYear, from: weekStart)
    }
}

extension Date {
    /// 例如「12月10日 周三」
    var dayWithWeekday: String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "zh_CN")
        f.dateFormat = "M月d日 EEE"
        return f.string(from: self)
    }

    var timeLabel: String {
        let f = DateFormatter()
        f.dateFormat = "HH:mm"
        return f.string(from: self)
    }
}

func percentText(_ value: Double?) -> String {
    value.map { String(format: "%.0f%%", $0 * 100) } ?? "-"
}
