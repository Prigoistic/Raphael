import Foundation

@main
struct PersonalSearchForkRuntimeCheck {
    static func main() {
        let expectedHosted = CommandLine.arguments.dropFirst().first == "hosted"
        guard !AppRuntime.isRunningTests, AppRuntime.isHostedByTooling == expectedHosted else {
            fputs("Fork runtime identity check failed for \(Bundle.main.bundleIdentifier ?? "missing identity")\n", stderr)
            exit(1)
        }
        print("Runtime identity \(Bundle.main.bundleIdentifier ?? "unknown"): \(expectedHosted ? "tooling" : "application") — passed")
    }
}
