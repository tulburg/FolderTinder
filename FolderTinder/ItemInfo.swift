import CoreServices
import Foundation

/// The info line under the preview (S-2 req 11, D-5): name · size · Added · Opened.
struct ItemInfo: Equatable {
    var size: String?
    var added: String?
    var opened: String?

    var details: String {
        [size, added.map { "Added \($0)" }, opened].compactMap { $0 }.joined(separator: " \u{00B7} ")
    }

    /// Reads sizes and dates from the system. A folder's size is its total, so call off the main thread.
    static func load(_ url: URL, now: Date = .now) -> ItemInfo {
        let keys: Set<URLResourceKey> = [.isDirectoryKey, .isPackageKey, .totalFileAllocatedSizeKey,
                                         .fileSizeKey, .addedToDirectoryDateKey]
        let values = try? url.resourceValues(forKeys: keys)
        let bytes: Int64?
        if values?.isDirectory == true {
            bytes = folderSize(url)
        } else {
            bytes = (values?.fileSize).map(Int64.init)
        }
        var info = ItemInfo()
        info.size = bytes.map { ByteCountFormatter.string(fromByteCount: $0, countStyle: .file) }
        info.added = values?.addedToDirectoryDate.map { short(since: $0, now: now) }
        if let item = MDItemCreateWithURL(nil, url as CFURL) {
            if let used = MDItemCopyAttribute(item, kMDItemLastUsedDate) as? Date {
                info.opened = "Opened \(short(since: used, now: now))"
            } else {
                info.opened = "Never opened"
            }
        }
        return info
    }

    private static func folderSize(_ url: URL) -> Int64 {
        guard let walk = FileManager.default.enumerator(
            at: url, includingPropertiesForKeys: [.totalFileAllocatedSizeKey, .fileSizeKey]) else { return 0 }
        var total: Int64 = 0
        for case let file as URL in walk {
            let v = try? file.resourceValues(forKeys: [.totalFileAllocatedSizeKey, .fileSizeKey])
            total += Int64(v?.fileSize ?? v?.totalFileAllocatedSize ?? 0)
        }
        return total
    }

    /// Short relative time: now, 5m, 3h, 2d, 1w, 3mo, 2y, followed by "ago".
    static func short(since date: Date, now: Date) -> String {
        let s = max(0, now.timeIntervalSince(date))
        let minute = 60.0, hour = 3600.0, day = 86400.0
        let text: String
        switch s {
        case ..<minute: return "now"
        case ..<hour: text = "\(Int(s / minute))m"
        case ..<day: text = "\(Int(s / hour))h"
        case ..<(7 * day): text = "\(Int(s / day))d"
        case ..<(30 * day): text = "\(Int(s / (7 * day)))w"
        case ..<(365 * day): text = "\(Int(s / (30 * day)))mo"
        default: text = "\(Int(s / (365 * day)))y"
        }
        return "\(text) ago"
    }
}
