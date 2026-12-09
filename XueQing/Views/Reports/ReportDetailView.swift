import SwiftUI

struct ReportDetailView: View {
    @Bindable var report: WeeklyReport

    @State private var editing = false
    @State private var pdfURL: URL?

    var body: some View {
        ScrollView {
            if editing {
                XueQingCard {
                    Text("编辑报告正文")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(XueQingTheme.chipForeground)
                        .padding(.bottom, 8)
                    TextEditor(text: $report.content)
                        .frame(minHeight: 460)
                        .scrollContentBackground(.hidden)
                        .padding(8)
                        .background(XueQingTheme.cardAltBackground, in: RoundedRectangle(cornerRadius: 12))
                }
                .padding(16)
            } else {
                ReportContentView(report: report)
                    .padding(16)
            }
        }
        .background(XueQingTheme.pageBackground.ignoresSafeArea())
        .navigationTitle(report.student?.name ?? "学情周报")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                Button(editing ? "完成" : "编辑") {
                    if editing { pdfURL = ReportPDF.make(report) }
                    editing.toggle()
                }
                .fontWeight(.semibold)
                if let pdfURL, !editing {
                    ShareLink(item: pdfURL) {
                        Image(systemName: "square.and.arrow.up")
                            .environment(\.symbolVariants, .none)
                    }
                }
            }
        }
        .task {
            pdfURL = ReportPDF.make(report)
        }
    }
}
