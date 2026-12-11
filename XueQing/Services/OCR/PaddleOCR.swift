import CoreML
import CoreGraphics
import Accelerate
import Foundation

/// 内置的 PaddleOCR（PP-OCRv5 手机版：检测 + 识别），模型已转成 Core ML，随安装包一起分发。
///
/// 流程和 PaddleOCR / RapidOCR 官方推理一致：
/// 1. 检测：长边缩到 960（32 的倍数），BGR 通道按 ImageNet 均值方差归一化，输出每个像素是文字的概率；
///    概率 > 0.3 的像素连成块，块内平均概率 ≥ 0.6 的保留，再按 1.5 倍向外扩一圈得到文字框；
/// 2. 识别：每个框裁出来缩放到高 48，宽按比例（不足 320 补 0），归一化到 [-1, 1]，
///    输出每一列属于 18385 个字符的概率，按 CTC 规则去掉空白和重复得到文字。
/// 模型转换脚本见仓库 scripts/convert_ppocr_coreml.py。
final class PaddleOCR: @unchecked Sendable {
    static let shared = PaddleOCR()

    private let lock = NSLock()
    private var det: MLModel?
    private var rec: MLModel?
    /// 下标 0 是 CTC 空白，最后一个是空格
    private var characters: [String] = []

    private let detLimit = 960
    private let detThreshold: Float = 0.3
    private let boxThreshold: Float = 0.6
    private let unclipRatio: Float = 1.5
    private let recHeight = 48
    private let recMinWidth = 320
    private let recMaxWidth = 3200
    private let minConfidence = 0.5

    func recognize(_ image: CGImage) throws -> [OCRLine] {
        lock.lock()
        defer { lock.unlock() }
        try loadIfNeeded()
        guard let det, let rec else { throw OCRError.modelMissing }

        let boxes = try detect(image, model: det)
        let W = CGFloat(image.width), H = CGFloat(image.height)
        var lines: [OCRLine] = []
        for box in boxes {
            guard let crop = image.cropping(to: box.integral) else { continue }
            guard let recognized = try recognizeLine(crop, model: rec),
                  recognized.confidence >= minConfidence else { continue }
            let trimmed = recognized.text.trimmingCharacters(in: .whitespaces)
            guard !trimmed.isEmpty else { continue }
            lines.append(OCRLine(
                text: trimmed,
                rect: CGRect(x: box.minX / W, y: box.minY / H, width: box.width / W, height: box.height / H),
                confidence: recognized.confidence
            ))
        }
        return lines.sorted(by: OCRLineOrder.before)
    }

    // MARK: - 加载

    private func loadIfNeeded() throws {
        guard det == nil || rec == nil || characters.isEmpty else { return }
        guard let detURL = Bundle.main.url(forResource: "PPOCRDet", withExtension: "mlmodelc"),
              let recURL = Bundle.main.url(forResource: "PPOCRRec", withExtension: "mlmodelc"),
              let dictURL = Bundle.main.url(forResource: "ppocrv5_dict", withExtension: "txt"),
              let dict = try? String(contentsOf: dictURL, encoding: .utf8)
        else { throw OCRError.modelMissing }

        let config = MLModelConfiguration()
        config.computeUnits = .all
        det = try MLModel(contentsOf: detURL, configuration: config)
        rec = try MLModel(contentsOf: recURL, configuration: config)

        var words = dict.components(separatedBy: "\n").map { $0.replacingOccurrences(of: "\r", with: "") }
        while words.last == "" { words.removeLast() }
        characters = ["blank"] + words + [" "]
    }

    // MARK: - 检测

    private func detect(_ image: CGImage, model: MLModel) throws -> [CGRect] {
        let W = image.width, H = image.height
        let scale = min(1, Double(detLimit) / Double(max(W, H)))
        let w = max(32, Int((Double(W) * scale / 32).rounded()) * 32)
        let h = max(32, Int((Double(H) * scale / 32).rounded()) * 32)

        let pixels = TextRecognizer.rgbaPixels(image, width: w, height: h)
        let input = try MLMultiArray(shape: [1, 3, NSNumber(value: h), NSNumber(value: w)], dataType: .float32)
        let plane = w * h
        // BGR 顺序：通道 0 是蓝色
        let mean: [Float] = [0.485, 0.456, 0.406]
        let std: [Float] = [0.229, 0.224, 0.225]
        let rgbaOffset = [2, 1, 0]
        let ptr = input.dataPointer.bindMemory(to: Float.self, capacity: 3 * plane)
        for c in 0..<3 {
            let o = rgbaOffset[c], m = mean[c], s = std[c]
            for i in 0..<plane {
                ptr[c * plane + i] = (Float(pixels[i * 4 + o]) / 255 - m) / s
            }
        }

        let output = try model.prediction(from: MLDictionaryFeatureProvider(dictionary: ["x": MLFeatureValue(multiArray: input)]))
        guard let probArray = output.featureValue(for: "prob")?.multiArrayValue else { return [] }
        let prob = MLShapedArray<Float>(probArray).scalars
        guard prob.count == plane else { return [] }

        // 连通块
        var visited = [Bool](repeating: false, count: plane)
        var stack: [Int] = []
        var boxes: [CGRect] = []
        let sx = CGFloat(W) / CGFloat(w), sy = CGFloat(H) / CGFloat(h)
        for start in 0..<plane where !visited[start] && prob[start] > detThreshold {
            visited[start] = true
            stack.append(start)
            var minX = w, maxX = 0, minY = h, maxY = 0, count = 0
            var score: Float = 0
            while let i = stack.popLast() {
                let x = i % w, y = i / w
                count += 1
                score += prob[i]
                minX = min(minX, x); maxX = max(maxX, x)
                minY = min(minY, y); maxY = max(maxY, y)
                if x > 0, !visited[i - 1], prob[i - 1] > detThreshold {
                    visited[i - 1] = true; stack.append(i - 1)
                }
                if x < w - 1, !visited[i + 1], prob[i + 1] > detThreshold {
                    visited[i + 1] = true; stack.append(i + 1)
                }
                if y > 0, !visited[i - w], prob[i - w] > detThreshold {
                    visited[i - w] = true; stack.append(i - w)
                }
                if y < h - 1, !visited[i + w], prob[i + w] > detThreshold {
                    visited[i + w] = true; stack.append(i + w)
                }
            }
            guard count >= 10, score / Float(count) >= boxThreshold else { continue }
            let bw = Float(maxX - minX + 1), bh = Float(maxY - minY + 1)
            guard min(bw, bh) >= 3 else { continue }
            // 模型输出的文字区域比实际笔画窄，按面积/周长向外扩
            let d = CGFloat(bw * bh * unclipRatio / (2 * (bw + bh)))
            let rect = CGRect(x: (CGFloat(minX) - d) * sx,
                              y: (CGFloat(minY) - d) * sy,
                              width: (CGFloat(bw) + 2 * d) * sx,
                              height: (CGFloat(bh) + 2 * d) * sy)
                .intersection(CGRect(x: 0, y: 0, width: W, height: H))
            if !rect.isNull, rect.width >= 4, rect.height >= 4 { boxes.append(rect) }
        }
        return boxes
    }

    // MARK: - 识别

    private func recognizeLine(_ crop: CGImage, model: MLModel) throws -> (text: String, confidence: Double)? {
        guard crop.width > 0, crop.height > 0 else { return nil }
        let resizedWidth = min(recMaxWidth, max(1, Int((Double(recHeight) * Double(crop.width) / Double(crop.height)).rounded(.up))))
        let width = max(recMinWidth, resizedWidth)
        let pixels = TextRecognizer.rgbaPixels(crop, width: resizedWidth, height: recHeight)

        let input = try MLMultiArray(shape: [1, 3, NSNumber(value: recHeight), NSNumber(value: width)], dataType: .float32)
        let plane = recHeight * width
        let ptr = input.dataPointer.bindMemory(to: Float.self, capacity: 3 * plane)
        ptr.initialize(repeating: 0, count: 3 * plane)
        let rgbaOffset = [2, 1, 0]
        for c in 0..<3 {
            let o = rgbaOffset[c]
            for y in 0..<recHeight {
                for x in 0..<resizedWidth {
                    let v = Float(pixels[(y * resizedWidth + x) * 4 + o]) / 255
                    ptr[c * plane + y * width + x] = (v - 0.5) / 0.5
                }
            }
        }

        let output = try model.prediction(from: MLDictionaryFeatureProvider(dictionary: ["x": MLFeatureValue(multiArray: input)]))
        guard let logitsArray = output.featureValue(for: "logits")?.multiArrayValue else { return nil }
        let shape = logitsArray.shape.map { $0.intValue }
        guard shape.count == 3 else { return nil }
        let steps = shape[1], classes = shape[2]
        let scores = MLShapedArray<Float>(logitsArray).scalars
        guard scores.count == steps * classes else { return nil }

        var text = ""
        var confidences: [Float] = []
        var last = 0
        scores.withUnsafeBufferPointer { buffer in
            for t in 0..<steps {
                var maxValue: Float = 0
                var maxIndex: vDSP_Length = 0
                vDSP_maxvi(buffer.baseAddress! + t * classes, 1, &maxValue, &maxIndex, vDSP_Length(classes))
                let k = Int(maxIndex)
                if k != 0 && k != last && k < characters.count {
                    text += characters[k]
                    confidences.append(maxValue)
                }
                last = k
            }
        }
        guard !confidences.isEmpty else { return nil }
        let mean = Double(confidences.reduce(0, +)) / Double(confidences.count)
        return (text: text, confidence: mean)
    }
}
