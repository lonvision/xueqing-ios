import SwiftUI
import SwiftData

@main
struct XueQingApp: App {
    var body: some Scene {
        WindowGroup {
            RootView()
        }
        .modelContainer(for: [
            ClassGroup.self,
            Student.self,
            Submission.self,
            WeeklyReport.self,
        ])
    }
}

struct RootView: View {
    @Environment(\.modelContext) private var context

    var body: some View {
        TabView {
            CaptureHomeView()
                .tabItem { Label("拍作业", systemImage: "camera.viewfinder") }
            ClassListView()
                .tabItem { Label("学生", systemImage: "person.3") }
            ReportsHomeView()
                .tabItem { Label("报告", systemImage: "doc.text.magnifyingglass") }
            SettingsView()
                .tabItem { Label("设置", systemImage: "gearshape") }
        }
        .task {
            AnalysisCoordinator.shared.resetInterrupted(in: context)
        }
    }
}
