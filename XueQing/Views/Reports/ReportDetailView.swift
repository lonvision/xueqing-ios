import SwiftUI

struct ReportDetailView: View {
    @Bindable var report: WeeklyReport

    @State private var editing = false
    @State private var pdfURL: URL?

    var body: some View {
        ScrollView {
            if editing {
                VStack(alignment: .leading) {
                    Text("编辑报告正文").font(.headline)
                    TextEditor(text: $report.content)
                        .frame(minHeight: 480)
                        .border(Color.gray.opacity(0.3))
                }
                .padding()
            } else {
                ReportContentView(report: report)
                    .padding()
            }
        }
        .navigationTitle(report.student?.name ?? "报告")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                Button(editing ? "完成" : "编辑") {
                    if editing { pdfURL = ReportPDF.make(report) }
                    editing.toggle()
                }
                if let pdfURL, !editing {
                    ShareLink(item: pdfURL) {
                        Image(systemName: "square.and.arrow.up")
                    }
                }
            }
        }
        .task {
            pdfURL = ReportPDF.make(report)
        }
    }
}
