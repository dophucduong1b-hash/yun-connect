import Cocoa
import FlutterMacOS

@main
class AppDelegate: FlutterAppDelegate {
  override func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
    return true
  }

  override func applicationSupportsSecureRestorableState(_ app: NSApplication) -> Bool {
    return true
  }

  override func application(_ application: NSApplication, open urls: [URL]) {
    super.application(application, open: urls)
    let paths = urls.map { $0.path }
    if let window = NSApp.windows.compactMap({ $0 as? MainFlutterWindow }).first {
      window.emitExternalFiles(paths)
    }
  }
}
