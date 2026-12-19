import Foundation

// A known command runs headless and exits; anything else opens the app.
if let status = CommandLineTool.run(Array(CommandLine.arguments.dropFirst())) {
    exit(status)
}
ThemeManagerApp.main()
