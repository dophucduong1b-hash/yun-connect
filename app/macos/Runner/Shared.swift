import Foundation
import Defaults

let sharedDefaults = UserDefaults.standard

typealias FileBookmarkData = Data
extension Defaults.Keys {
    static let pendingFiles = Key<[FileBookmarkData]>("pendingFiles", default: [], suite: sharedDefaults)
    static let pendingStrings = Key<[String]>("pendingStrings", default: [], suite: sharedDefaults)
    static let destinationFolderBookmark = Key<FileBookmarkData?>("destinationFolderBookmark", default: nil, suite: .standard)
}

func createBookmarkForFile(at url: URL) -> FileBookmarkData? {
    do {
        return try (url as NSURL).bookmarkData(
            options: .minimalBookmark,
            includingResourceValuesForKeys: nil,
            relativeTo: nil
        )
    } catch {
        print("Failed to create bookmark for \(url): \(error)")
        return nil
    }
}
