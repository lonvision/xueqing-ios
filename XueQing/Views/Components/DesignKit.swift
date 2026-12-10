import SwiftUI
import SwiftData

// MARK: - 图标色（方案 B：深空底色 + 白纸作业 + 红圈错题 + 三色上升柱 + 金色星光）

/// 页面用的语义色，全部取自应用图标：
/// - 天蓝（第一根柱）：已拍 / 已批改 / 成绩好
/// - 靛紫（第二根柱）：主操作、AI 批改中、成绩中等
/// - 珊瑚红（第三根柱）：错题、需关注、成绩差
/// - 金色星光：AI 相关（待批改、AI 批改、生成报告）
/// 每种颜色有浅色和深色两个版本，保证文字对比度。
enum Theme {
    /// 主色：按钮填充（配白字）
    static let accent = Color.adaptive(light: 0x4F46E5, dark: 0x6366F1)
    /// 主色文字：链接、浅底上的强调字
    static let accentText = XueQingTheme.chipForeground
    static let background = XueQingTheme.pageBackground
    static let card = XueQingTheme.cardBackground
    static let border = XueQingTheme.subtleBorder

    static let sky = Color.adaptive(light: 0x0369A1, dark: 0x7DD3FC)
    static let indigo = Color.adaptive(light: 0x4F46E5, dark: 0xC7D2FE)
    static let coral = Color.adaptive(light: 0xE11D48, dark: 0xFDA4AF)
    static let gold = Color.adaptive(light: 0xB45309, dark: 0xFCD34D)

    static let success = sky
    static let info = indigo
    static let warning = gold
    static let danger = coral
    static let neutral = XueQingTheme.textSecondary

    static let skyGradient = LinearGradient(colors: [XueQingTheme.barSkyStart, XueQingTheme.barSkyEnd], startPoint: .top, endPoint: .bottom)
    static let indigoGradient = LinearGradient(colors: [XueQingTheme.barIndigoStart, XueQingTheme.barIndigoEnd], startPoint: .top, endPoint: .bottom)
    static let coralGradient = LinearGradient(colors: [XueQingTheme.barCoralStart, XueQingTheme.barCoralEnd], startPoint: .top, endPoint: .bottom)
    /// 横向的三色光谱（进度条）
    static let spectrum = XueQingTheme.progressSpectrumGradient
    /// 主按钮渐变
    static let actionGradient = XueQingTheme.primaryActionGradient

    /// 正确率对应的柱子颜色：≥85% 天蓝，65–85% 靛紫，<65% 珊瑚红
    static func gradient(forAccuracy v: Double) -> LinearGradient {
        v >= 0.85 ? skyGradient : v >= 0.65 ? indigoGradient : coralGradient
    }

    static func color(forAccuracy v: Double) -> Color {
        v >= 0.85 ? sky : v >= 0.65 ? indigo : coral
    }

    /// 错误类型的色块：按设置里的顺序取色，不在列表里的用灰色
    static func color(forErrorType type: String) -> Color {
        let palette: [Color] = [coral, indigo, sky, gold,
                                Color.adaptive(light: 0x7C3AED, dark: 0xDDD6FE),
                                Color.adaptive(light: 0xBE185D, dark: 0xF9A8D4)]
        guard let i = AppConfig.errorTypes.firstIndex(of: type) else { return neutral }
        return palette[i % palette.count]
    }

    static func gradient(forErrorType type: String) -> LinearGradient {
        switch (AppConfig.errorTypes.firstIndex(of: type) ?? 2) % 3 {
        case 0: coralGradient
        case 1: indigoGradient
        default: skyGradient
        }
    }
}

/// 金色星光（图标上的四角星），表示 AI
struct AIStar: View {
    var size: CGFloat = 16

    var body: some View {
        Image(systemName: "sparkle")
            .font(.system(size: size, weight: .bold))
            .foregroundStyle(XueQingTheme.starlightGold)
            .accessibilityHidden(true)
    }
}

/// 主操作按钮的外观：靛紫渐变 + 白字
struct GradientButtonLabel<Label: View>: View {
    var height: CGFloat = 50
    @ViewBuilder var label: Label

    var body: some View {
        label
            .font(.headline)
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity, minHeight: height)
            .background(Theme.actionGradient, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .shadow(color: XueQingTheme.nebulaIndigo.opacity(0.35), radius: 10, x: 0, y: 6)
    }
}

/// 错题题号：图标同款红色椭圆圈
struct MistakeNumber: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.subheadline.weight(.heavy))
            .foregroundStyle(Theme.coral)
            .lineLimit(1)
            .minimumScaleFactor(0.6)
            .frame(width: 34, height: 24)
            .overlay(Ellipse().stroke(XueQingTheme.crimsonRed, lineWidth: 2.5))
    }
}

/// 一根带数字和标签的竖向光谱柱（今日主卡片用）
struct TrioBar: View {
    let value: Int
    let label: String
    let gradient: LinearGradient
    /// 0–1，决定柱高
    let ratio: Double

    var body: some View {
        VStack(spacing: 6) {
            Text("\(value)")
                .font(.title3.weight(.black).monospacedDigit())
                .foregroundStyle(.white)
            Capsule()
                .fill(gradient)
                .frame(width: 24, height: 24 + 70 * max(0, min(ratio, 1)))
                .shadow(color: .black.opacity(0.3), radius: 6, x: 0, y: 4)
            Text(label)
                .font(.caption)
                .foregroundStyle(Color(hex: 0xCBD5E1))
        }
        .frame(width: 54)
        .accessibilityElement(children: .combine)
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
    /// 卡片顶部的色条（三色之一）
    var stripe: LinearGradient?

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
        .overlay(alignment: .top) {
            if let stripe {
                stripe
                    .frame(height: 3)
                    .clipShape(UnevenRoundedRectangle(topLeadingRadius: 14, topTrailingRadius: 14, style: .continuous))
            }
        }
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

/// 最近几次正确率的小柱状图（值 0–1），按高低分三色
struct MiniBars: View {
    let values: [Double]

    var body: some View {
        HStack(alignment: .bottom, spacing: 3) {
            ForEach(Array(values.enumerated()), id: \.offset) { _, v in
                Capsule()
                    .fill(Theme.gradient(forAccuracy: v))
                    .frame(width: 5, height: max(4, 24 * v))
            }
        }
        .frame(height: 24, alignment: .bottom)
        .accessibilityHidden(true)
    }
}

/// 横向条形
struct BarRow: View {
    let label: String
    let count: Int
    let maxCount: Int
    var fill: LinearGradient = Theme.indigoGradient

    var body: some View {
        HStack(spacing: 8) {
            Text(label)
                .font(.subheadline)
                .frame(width: 76, alignment: .leading)
                .lineLimit(1)
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.primary.opacity(0.08))
                    Capsule().fill(fill)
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
