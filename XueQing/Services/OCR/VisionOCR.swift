import Vision
import CoreGraphics

/// iOS 自带的文字识别
enum VisionOCR {
    static func recognize(_ image: CGImage) throws -> [OCRLine] {
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.recognitionLanguages = ["zh-Hans", "en-US"]
        request.usesLanguageCorrection = false
        try VNImageRequestHandler(cgImage: image, options: [:]).perform([request])
        return (request.results ?? []).compactMap { observation in
            guard let candidate = observation.topCandidates(1).first else { return nil }
            let text = candidate.string.trimmingCharacters(in: .whitespaces)
            guard !text.isEmpty else { return nil }
            // Vision 的坐标原点在左下角，换成左上角
            let b = observation.boundingBox
            return OCRLine(text: text,
                           rect: CGRect(x: b.minX, y: 1 - b.maxY, width: b.width, height: b.height),
                           confidence: Double(candidate.confidence))
        }
        .sorted(by: OCRLineOrder.before)
    }
}

/// 按阅读顺序排序：先上后下，同一行从左到右
enum OCRLineOrder {
    static func before(_ a: OCRLine, _ b: OCRLine) -> Bool {
        let rowA = row(a), rowB = row(b)
        return rowA != rowB ? rowA < rowB : a.rect.minX < b.rect.minX
    }

    /// 以 1/60 照片高度为一档，把中心线接近的框归到同一行
    private static func row(_ line: OCRLine) -> Int {
        Int((line.rect.midY * 60).rounded(.down))
    }
}
