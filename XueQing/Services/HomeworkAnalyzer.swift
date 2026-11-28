import Foundation
import SwiftData

struct AnalysisResult: Decodable {
    var total: Int
    var correct: Int
    var mistakes: [Mistake]
    var summary: String
}

/// 把作业照片交给 AI，得到固定格式的批改结果。
/// 注意：不会把学生姓名发给 AI。
enum HomeworkAnalyzer {
    static func analyze(images: [Data], subject: String, title: String, client: AIClient) async throws -> AnalysisResult {
        guard !images.isEmpty else { throw AIError.badResponse("没有找到照片文件") }
        let errorTypes = AppConfig.errorTypes
        let grade = AppConfig.grade

        let system = """
        你是一名经验丰富的\(grade)\(subject)老师，正在批改学生的作业照片。
        请逐题判断学生答案是否正确：
        - 如果照片上已有老师的批改痕迹（对勾、叉、分数），以批改痕迹为准；
        - 否则由你自己判断；看不清的题按正确处理，并在 note 里注明“看不清”。
        输出要求：
        - total：本次作业的题目总数（小题算一题）；correct：正确题数。
        - mistakes：每道错题一项。no 用照片上的题号；type 只能从给定的错误类型中选；
          point 写对应的知识点（10 字以内）；note 用一句话说明错在哪里。
        - 每道错题还要标出位置，用于在照片上圈出来：
          page 是错题所在照片的页码（从 1 开始，对应「第 N 页」）；
          box 是框住这道题（题干和学生作答）的矩形，使用 0–1000 的归一化坐标：
          照片左上角为 (0,0)，右下角为 (1000,1000)，x 向右、y 向下；
          x1,y1 为矩形左上角，x2,y2 为矩形右下角。框尽量贴合，宁可稍大也不要漏掉作答内容。
        - summary：一句话评语（40 字以内），客观、具体，面向老师。
        """

        let prompt = """
        科目：\(subject)
        作业：\(title.isEmpty ? "日常作业" : title)
        共 \(images.count) 页照片，请批改。
        """

        let text = try await client.complete(
            system: system,
            text: prompt,
            images: images,
            schema: schema(errorTypes: errorTypes)
        )
        var result = try AIClient.decodeJSON(AnalysisResult.self, from: text)
        result.total = max(result.total, 0)
        result.correct = min(max(result.correct, 0), result.total)
        let pageCount = images.count
        result.mistakes = result.mistakes.map { m in
            var m = m
            if let p = m.page, !(1...pageCount).contains(p) { m.page = nil }
            if m.page == nil && pageCount == 1 && m.box != nil { m.page = 1 }
            return m
        }
        return result
    }

    static func schema(errorTypes: [String]) -> [String: Any] {
        let typesJSON = (try? JSONEncoder().encode(errorTypes)).flatMap { String(data: $0, encoding: .utf8) } ?? "[]"
        let json = """
        {
          "type": "object",
          "properties": {
            "total": {"type": "integer"},
            "correct": {"type": "integer"},
            "mistakes": {
              "type": "array",
              "items": {
                "type": "object",
                "properties": {
                  "no": {"type": "string"},
                  "type": {"type": "string", "enum": \(typesJSON)},
                  "point": {"type": "string"},
                  "note": {"type": "string"},
                  "page": {"type": "integer"},
                  "box": {
                    "type": "object",
                    "properties": {
                      "x1": {"type": "integer"},
                      "y1": {"type": "integer"},
                      "x2": {"type": "integer"},
                      "y2": {"type": "integer"}
                    },
                    "required": ["x1", "y1", "x2", "y2"],
                    "additionalProperties": false
                  }
                },
                "required": ["no", "type", "point", "note", "page", "box"],
                "additionalProperties": false
              }
            },
            "summary": {"type": "string"}
          },
          "required": ["total", "correct", "mistakes", "summary"],
          "additionalProperties": false
        }
        """
        return (try? JSONSerialization.jsonObject(with: Data(json.utf8))) as? [String: Any] ?? [:]
    }
}

/// 后台分析队列：最多同时 2 个请求，避免连拍几十份时触发限流。
@MainActor
final class AnalysisCoordinator {
    static let shared = AnalysisCoordinator()

    private var queue: [Submission] = []
    private var queuedIDs: Set<PersistentIdentifier> = []
    private var active = 0
    private let maxConcurrent = 2

    func enqueue(_ submission: Submission) {
        let id = submission.persistentModelID
        guard !queuedIDs.contains(id) else { return }
        queuedIDs.insert(id)
        submission.status = .pending
        submission.errorMessage = nil
        queue.append(submission)
        pump()
    }

    /// 批量加入批改队列（只处理还没有结果的）
    func enqueueAll(_ submissions: [Submission]) {
        for submission in submissions where submission.needsGrading {
            enqueue(submission)
        }
    }

    /// App 启动时调用：上次退出时还在队列里的作业，恢复为「未批改」
    func resetInterrupted(in context: ModelContext) {
        let pending = AnalysisStatus.pending.rawValue
        let analyzing = AnalysisStatus.analyzing.rawValue
        let descriptor = FetchDescriptor<Submission>(
            predicate: #Predicate { $0.statusRaw == pending || $0.statusRaw == analyzing }
        )
        guard let stuck = try? context.fetch(descriptor), !stuck.isEmpty else { return }
        for submission in stuck where !queuedIDs.contains(submission.persistentModelID) {
            submission.status = .unanalyzed
        }
        try? context.save()
    }

    private func pump() {
        while active < maxConcurrent, !queue.isEmpty {
            let submission = queue.removeFirst()
            active += 1
            Task {
                await run(submission)
                active -= 1
                queuedIDs.remove(submission.persistentModelID)
                pump()
            }
        }
    }

    private func run(_ submission: Submission) async {
        submission.status = .analyzing
        do {
            let client = try AIClient.make(for: .analysis)
            let images = submission.imageFileNames.compactMap { ImageStore.data($0) }
            let result = try await HomeworkAnalyzer.analyze(
                images: images,
                subject: submission.subject,
                title: submission.title,
                client: client
            )
            submission.totalCount = result.total
            submission.correctCount = result.correct
            submission.mistakes = result.mistakes
            submission.summary = result.summary
            submission.reviewed = false
            submission.status = .done
        } catch {
            submission.status = .failed
            submission.errorMessage = error.localizedDescription
        }
        try? submission.modelContext?.save()
    }
}
