import SwiftUI
import PhotosUI

/// 文字识别测试：选一张作业照片，用两种引擎分别识别，对比效果和速度
struct OCRTestView: View {
    @AppStorage(AppConfig.Keys.ocrEngine) private var defaultEngineRaw = OCREngine.paddle.rawValue
    @State private var pickerItem: PhotosPickerItem?
    @State private var image: UIImage?
    @State private var engine: OCREngine = .current
    @State private var results: [OCREngine: OCRResult] = [:]
    @State private var running = false
    @State private var errorText: String?
    @State private var showBoxes = true

    private var result: OCRResult? { results[engine] }

    var body: some View {
        List {
            Section {
                PhotosPicker(selection: $pickerItem, matching: .images, photoLibrary: .shared()) {
                    Label(image == nil ? "从相册选一张作业照片" : "换一张照片", systemImage: "photo.on.rectangle")
                }
                Picker("识别引擎", selection: $engine) {
                    ForEach(OCREngine.allCases) { Text($0.label).tag($0) }
                }
                .pickerStyle(.segmented)
            } footer: {
                Text(engine.detail)
            }

            if let image {
                Section {
                    preview(image)
                        .listRowInsets(EdgeInsets())
                    Toggle("在照片上框出识别到的文字", isOn: $showBoxes)
                } header: {
                    HStack {
                        Text("照片")
                        Spacer()
                        if running {
                            ProgressView().controlSize(.small)
                        }
                    }
                }

                if !results.isEmpty {
                    Section("对比") {
                        ForEach(OCREngine.allCases) { e in
                            HStack {
                                Text(e.label)
                                Spacer()
                                if let r = results[e] {
                                    Text("\(r.lines.count) 行 · \(String(format: "%.1f", r.duration)) 秒")
                                        .foregroundStyle(.secondary)
                                        .monospacedDigit()
                                } else {
                                    Text("未识别").foregroundStyle(.tertiary)
                                }
                            }
                        }
                        if engine.rawValue != defaultEngineRaw {
                            Button("把「\(engine.label)」设为默认引擎") {
                                defaultEngineRaw = engine.rawValue
                            }
                        }
                    }
                }

                if let result {
                    Section {
                        if result.lines.isEmpty {
                            Text("没有识别到文字").foregroundStyle(.secondary)
                        }
                        ForEach(result.lines) { line in
                            HStack(alignment: .firstTextBaseline) {
                                Text(line.text)
                                    .textSelection(.enabled)
                                Spacer(minLength: 8)
                                Text(percentText(line.confidence))
                                    .font(.caption.monospacedDigit())
                                    .foregroundStyle(line.confidence >= 0.8 ? Theme.sky : Theme.gold)
                            }
                        }
                    } header: {
                        Text("识别结果（\(result.engine.label)）")
                    } footer: {
                        if let detected = SubjectDetector.classify(result.text) {
                            Text("按这些文字判断科目：\(detected.subject)")
                        } else {
                            Text("按这些文字判断不出科目")
                        }
                    }
                }
            }
        }
        .navigationTitle("文字识别测试")
        .navigationBarTitleDisplayMode(.inline)
        .onChange(of: pickerItem) { _, item in
            guard let item else { return }
            Task {
                if let data = try? await item.loadTransferable(type: Data.self), let img = UIImage(data: data) {
                    image = img
                    results = [:]
                    await run()
                } else {
                    errorText = "照片读取失败"
                }
            }
        }
        .onChange(of: engine) { _, _ in
            if results[engine] == nil { Task { await run() } }
        }
        .errorAlert($errorText)
    }

    private func preview(_ image: UIImage) -> some View {
        Image(uiImage: image)
            .resizable()
            .scaledToFit()
            .overlay {
                if showBoxes, let result {
                    GeometryReader { geo in
                        ForEach(result.lines) { line in
                            Rectangle()
                                .stroke(Theme.coral, lineWidth: 1.5)
                                .background(Theme.coral.opacity(0.08))
                                .frame(width: line.rect.width * geo.size.width,
                                       height: line.rect.height * geo.size.height)
                                .position(x: line.rect.midX * geo.size.width,
                                          y: line.rect.midY * geo.size.height)
                        }
                    }
                }
            }
            .background(Color.white)
    }

    private func run() async {
        guard let image, !running else { return }
        running = true
        defer { running = false }
        let current = engine
        do {
            results[current] = try await TextRecognizer.recognize(image, engine: current)
        } catch {
            errorText = "\(current.label) 识别失败：\(error.localizedDescription)"
        }
    }
}
