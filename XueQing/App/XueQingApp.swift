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
    @AppStorage(AppConfig.Keys.themeMode) private var themeModeRaw = AppThemeMode.system.rawValue

    private var themeMode: AppThemeMode {
        AppThemeMode(rawValue: themeModeRaw) ?? .system
    }

    var body: some View {
        TabView {
            CaptureHomeView()
                .tabItem {
                    Label("今日", systemImage: "camera")
                        .environment(\.symbolVariants, .none)
                }
            StudentsHomeView()
                .tabItem {
                    Label("学生", systemImage: "person.2")
                        .environment(\.symbolVariants, .none)
                }
            ReportsHomeView()
                .tabItem {
                    Label("周报", systemImage: "chart.bar")
                        .environment(\.symbolVariants, .none)
                }
            SettingsView()
                .tabItem {
                    Label("设置", systemImage: "slider.horizontal.3")
                        .environment(\.symbolVariants, .none)
                }
        }
        .tint(XueQingTheme.chipForeground)
        .preferredColorScheme(themeMode.colorScheme)
        .task {
            AnalysisCoordinator.shared.resetInterrupted(in: context)
        }
    }
}
