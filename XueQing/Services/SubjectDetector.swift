import UIKit
import Vision

/// 识别作业照片的科目：在本机用系统文字识别（不联网、不花 API 费用）读出文字，再按关键词和字符特征打分。
///
/// - 纸上直接写了科目名（如「数学练习」「English」）最可靠；
/// - 英语：拉丁字母占多数；
/// - 数学：数字、运算符多，或出现「计算、应用题、分数、面积」等词；
/// - 语文：「拼音、组词、古诗、阅读」等词，汉字多、数字少。
/// 把握不大时返回 nil，由老师自己选。
enum SubjectDetector {
    struct Result {
        let subject: String
        /// 0–1，越大越有把握
        let confidence: Double
    }

    /// 科目名关键词（出现即强信号）
    private static let namedSubjects: [(subject: String, words: [String])] = [
        ("数学", ["数学"]),
        ("语文", ["语文"]),
        ("英语", ["英语", "english"]),
        ("科学", ["科学"]),
        ("物理", ["物理"]),
        ("化学", ["化学"]),
        ("生物", ["生物"]),
        ("历史", ["历史"]),
        ("地理", ["地理"]),
        ("道德与法治", ["道德与法治", "道德与法制"]),
    ]

    private static let mathWords = ["计算", "口算", "竖式", "脱式", "列式", "解方程", "方程", "应用题", "分数", "小数",
                                    "面积", "周长", "体积", "厘米", "千克", "平方", "约分", "通分", "因数", "倍数",
                                    "乘法", "除法", "加法", "减法", "得数", "算一算", "估算", "角度"]
    private static let chineseWords = ["拼音", "生字", "组词", "造句", "词语", "近义词", "反义词", "古诗", "课文", "阅读",
                                       "默写", "作文", "句子", "偏旁", "部首", "笔画", "成语", "标点", "修辞", "照样子",
                                       "看拼音写词语", "形近字", "多音字", "日记"]
    private static let englishWords = ["unit", "lesson", "read", "write", "listen", "choose", "the", "and", "what", "words"]

    /// 识别一组照片的科目（最多看前 2 张）
    static func detect(_ images: [UIImage]) async -> Result? {
        let sample = Array(images.prefix(2))
        let text = await Task.detached(priority: .userInitiated) {
            sample.map(recognizeText).joined(separator: "\n")
        }.value
        return classify(text)
    }

    /// 根据识别出的文字判断科目
    static func classify(_ text: String) -> Result? {
        let lower = text.lowercased()
        guard lower.count >= 6 else { return nil }

        // 1. 纸上写了科目名
        for item in namedSubjects where item.words.contains(where: { lower.contains($0) }) {
            return Result(subject: item.subject, confidence: 0.95)
        }

        // 2. 字符特征 + 关键词打分
        var cjk = 0, latin = 0, digits = 0, ops = 0
        for scalar in lower.unicodeScalars {
            switch scalar.value {
            case 0x4E00...0x9FFF: cjk += 1
            case 0x61...0x7A: latin += 1
            case 0x30...0x39: digits += 1
            default:
                if "+-−×÷=＝÷/<>≈%".unicodeScalars.contains(scalar) { ops += 1 }
            }
        }
        let letters = max(cjk + latin, 1)

        var scores: [String: Double] = ["数学": 0, "语文": 0, "英语": 0]
        let latinRatio = Double(latin) / Double(letters)
        if latinRatio > 0.6 { scores["英语", default: 0] += 6 } else if latinRatio > 0.35 { scores["英语", default: 0] += 3 }
        scores["英语", default: 0] += Double(englishWords.filter { lower.contains($0) }.count) * 0.5

        let numeric = Double(digits + ops * 2) / Double(letters + digits + ops)
        if numeric > 0.35 { scores["数学", default: 0] += 5 } else if numeric > 0.18 { scores["数学", default: 0] += 3 }
        scores["数学", default: 0] += Double(mathWords.filter { lower.contains($0) }.count) * 2

        scores["语文", default: 0] += Double(chineseWords.filter { lower.contains($0) }.count) * 2
        if cjk > 40, numeric < 0.08, latinRatio < 0.15 { scores["语文", default: 0] += 3 }

        let ranked = scores.sorted { $0.value > $1.value }
        guard let top = ranked.first, top.value >= 3 else { return nil }
        let second = ranked.dropFirst().first?.value ?? 0
        guard top.value - second >= 2 else { return nil }
        let confidence = min(0.9, 0.5 + (top.value - second) / 20)
        return Result(subject: top.key, confidence: confidence)
    }

    // MARK: - 系统文字识别

    static func recognizeText(_ image: UIImage) -> String {
        guard let cg = image.cgImage else { return "" }
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.recognitionLanguages = ["zh-Hans", "en-US"]
        request.usesLanguageCorrection = false
        let handler = VNImageRequestHandler(cgImage: cg, orientation: orientation(of: image), options: [:])
        do {
            try handler.perform([request])
        } catch {
            return ""
        }
        return (request.results ?? [])
            .compactMap { $0.topCandidates(1).first?.string }
            .joined(separator: "\n")
    }

    private static func orientation(of image: UIImage) -> CGImagePropertyOrientation {
        switch image.imageOrientation {
        case .up: .up
        case .down: .down
        case .left: .left
        case .right: .right
        case .upMirrored: .upMirrored
        case .downMirrored: .downMirrored
        case .leftMirrored: .leftMirrored
        case .rightMirrored: .rightMirrored
        @unknown default: .up
        }
    }
}
