import Cocoa
import FlutterMacOS

class MainFlutterWindow: NSWindow {
  private var fileChannel: FlutterMethodChannel?

  override func awakeFromNib() {
    let flutterViewController = FlutterViewController()
    let windowFrame = NSRect(x: self.frame.origin.x, y: self.frame.origin.y, width: 1100, height: 800)
    self.contentViewController = flutterViewController
    self.setFrame(windowFrame, display: true)
    self.minSize = NSSize(width: 420, height: 640)
    self.title = "YunConnect"

    RegisterGeneratedPlugins(registry: flutterViewController)
    registerFileChannel(controller: flutterViewController)
    self.registerForDraggedTypes([.fileURL, .string])

    super.awakeFromNib()
  }

  /// Đăng ký MethodChannel `yun_connect/files` dùng NSOpenPanel, NSPasteboard và NSWorkspace gốc của macOS.
  private func registerFileChannel(controller: FlutterViewController) {
    let channel = FlutterMethodChannel(
      name: "yun_connect/files",
      binaryMessenger: controller.engine.binaryMessenger
    )
    self.fileChannel = channel

    channel.setMethodCallHandler { [weak self] call, result in
      guard let self = self else {
        result([])
        return
      }

      switch call.method {
      case "pickFiles":
        DispatchQueue.main.async {
          let panel = NSOpenPanel()
          panel.canChooseFiles = true
          panel.canChooseDirectories = false
          panel.allowsMultipleSelection = true
          panel.resolvesAliases = true
          panel.beginSheetModal(for: self) { response in
            if response == .OK {
              result(panel.urls.map { $0.path })
            } else {
              result([String]())
            }
          }
        }

      case "pickFolder":
        DispatchQueue.main.async {
          let panel = NSOpenPanel()
          panel.canChooseFiles = false
          panel.canChooseDirectories = true
          panel.allowsMultipleSelection = false
          panel.resolvesAliases = true
          panel.beginSheetModal(for: self) { response in
            if response == .OK, let url = panel.url {
              result([url.path])
            } else {
              result([String]())
            }
          }
        }

      case "readClipboard":
        DispatchQueue.main.async {
          let pb = NSPasteboard.general
          let urls = pb.readObjects(
            forClasses: [NSURL.self],
            options: [.urlReadingFileURLsOnly: true]
          ) as? [URL] ?? []
          let readableUrls = urls.filter { FileManager.default.isReadableFile(atPath: $0.path) }
          let sandboxBlockedFiles = !urls.isEmpty && readableUrls.isEmpty
          var filePaths = readableUrls.map { $0.path }
          // Khi Finder copy tệp, NSPasteboard thường kèm tên file ở .string — chỉ đọc text khi không phải copy file.
          let text = urls.isEmpty
            ? (pb.string(forType: .string) ?? pb.string(forType: .URL) ?? "")
            : ""

          if filePaths.isEmpty && !sandboxBlockedFiles {
            var pngData: Data? = pb.data(forType: .png)
            if pngData == nil,
               let tiff = pb.data(forType: .tiff),
               let rep = NSBitmapImageRep(data: tiff) {
              pngData = rep.representation(using: .png, properties: [:])
            }
            if pngData == nil,
               let image = NSImage(pasteboard: pb),
               let tiff = image.tiffRepresentation,
               let rep = NSBitmapImageRep(data: tiff) {
              pngData = rep.representation(using: .png, properties: [:])
            }
            if let data = pngData, !data.isEmpty {
              let dir = FileManager.default.temporaryDirectory
                .appendingPathComponent("yunconnect_clipboard", isDirectory: true)
              try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
              let fileName = "clipboard_\(Int(Date().timeIntervalSince1970 * 1000)).png"
              let dest = dir.appendingPathComponent(fileName)
              if (try? data.write(to: dest)) != nil {
                filePaths.append(dest.path)
              }
            }
          }

          result([
            "files": filePaths,
            "text": text,
            "sandboxBlockedFiles": sandboxBlockedFiles,
          ])
        }

      case "setWindowTheme":
        DispatchQueue.main.async {
          let mode = (call.arguments as? String) ?? "system"
          switch mode {
          case "dark":
            self.appearance = NSAppearance(named: .darkAqua)
          case "light":
            self.appearance = NSAppearance(named: .aqua)
          default:
            self.appearance = nil
          }
          result(true)
        }

      case "shareViaAirDrop":
        DispatchQueue.main.async {
          guard let rawPaths = call.arguments as? [String], !rawPaths.isEmpty else {
            result(false)
            return
          }
          let urls = rawPaths
            .filter { FileManager.default.fileExists(atPath: $0) }
            .map { URL(fileURLWithPath: $0) }
          guard !urls.isEmpty,
                let service = NSSharingService(named: .sendViaAirDrop) else {
            result(false)
            return
          }
          service.perform(withItems: urls)
          result(true)
        }

      case "openFolder":
        DispatchQueue.main.async {
          let args = call.arguments as? [String: Any]
          let rawPath = (args?["path"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
          let fallbackDir = FileManager.default
            .urls(for: .downloadsDirectory, in: .userDomainMask)
            .first?
            .appendingPathComponent("YunConnect")
          let targetPath = (rawPath != nil && !rawPath!.isEmpty)
            ? rawPath!
            : (fallbackDir?.path ?? NSHomeDirectory())

          var isDir: ObjCBool = false
          if FileManager.default.fileExists(atPath: targetPath, isDirectory: &isDir) {
            if isDir.boolValue {
              NSWorkspace.shared.open(URL(fileURLWithPath: targetPath))
            } else {
              NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: targetPath)])
            }
          } else {
            try? FileManager.default.createDirectory(
              atPath: targetPath,
              withIntermediateDirectories: true
            )
            NSWorkspace.shared.open(URL(fileURLWithPath: targetPath))
          }
          result(true)
        }

      case "clearStaging":
        result(nil)

      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }

  func emitExternalFiles(_ paths: [String]) {
    guard !paths.isEmpty else { return }
    DispatchQueue.main.async { [weak self] in
      self?.fileChannel?.invokeMethod("onFilesDropped", arguments: paths)
    }
  }

  override func becomeKey() {
    super.becomeKey()
    fileChannel?.invokeMethod("onWindowFocused", arguments: nil)
  }

  func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
    let pb = sender.draggingPasteboard
    let hasFiles = pb.canReadObject(
      forClasses: [NSURL.self],
      options: [.urlReadingFileURLsOnly: true]
    )
    let hasText = pb.canReadObject(forClasses: [NSString.self], options: nil)
    if hasFiles || hasText {
      DispatchQueue.main.async { [weak self] in
        self?.fileChannel?.invokeMethod("onDragEnter", arguments: nil)
      }
      return .copy
    }
    return []
  }

  func draggingExited(_ sender: NSDraggingInfo?) {
    DispatchQueue.main.async { [weak self] in
      self?.fileChannel?.invokeMethod("onDragExit", arguments: nil)
    }
  }

  func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
    DispatchQueue.main.async { [weak self] in
      self?.fileChannel?.invokeMethod("onDragExit", arguments: nil)
    }

    let pb = sender.draggingPasteboard
    if let urls = pb.readObjects(
      forClasses: [NSURL.self],
      options: [.urlReadingFileURLsOnly: true]
    ) as? [URL], !urls.isEmpty {
      let paths = urls.map { $0.path }
      DispatchQueue.main.async { [weak self] in
        self?.fileChannel?.invokeMethod("onFilesDropped", arguments: paths)
      }
      return true
    }

    if let text = pb.string(forType: .string), !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
      DispatchQueue.main.async { [weak self] in
        self?.fileChannel?.invokeMethod("onTextDropped", arguments: text)
      }
      return true
    }

    return false
  }
}
