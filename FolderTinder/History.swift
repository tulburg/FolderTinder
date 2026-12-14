import Foundation

/// Where sorting stopped in each folder (S-2 req 16, D-9): a plain text file, one line per
/// folder, "<folder path>\t<name of the last item decided>".
enum History {
    static var file: URL {
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return support.appendingPathComponent("FolderTinder/history.txt")
    }

    private static func key(_ folder: URL) -> String {
        folder.standardizedFileURL.path
    }

    private static func read() -> [(String, String)] {
        guard let text = try? String(contentsOf: file, encoding: .utf8) else { return [] }
        return text.split(separator: "\n").compactMap { line in
            let parts = line.split(separator: "\t", maxSplits: 1)
            return parts.count == 2 ? (String(parts[0]), String(parts[1])) : nil
        }
    }

    static func lastDecided(in folder: URL) -> String? {
        read().first { $0.0 == key(folder) }?.1
    }

    /// Sets the folder's line, or removes it when name is nil. Other folders' lines keep their order.
    static func set(_ name: String?, for folder: URL) {
        let k = key(folder)
        var lines = read().filter { $0.0 != k }
        if let name { lines.append((k, name)) }
        let text = lines.map { "\($0.0)\t\($0.1)\n" }.joined()
        try? FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? text.write(to: file, atomically: true, encoding: .utf8)
    }
}
