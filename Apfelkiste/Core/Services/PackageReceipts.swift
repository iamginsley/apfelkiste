import Foundation

/// Installer receipts: which .pkg put an app on the Mac, and what else it installed.
protocol ReceiptReading: Sendable {
    /// IDs of the packages that installed the app at `url`.
    func packages(containing url: URL) -> [String]
    /// Absolute paths of the files (not folders) a package installed.
    func installedFiles(of package: String) -> [URL]
}

/// Reads receipts through `pkgutil`, which needs no admin rights for reading.
struct PackageReceipts: ReceiptReading {
    /// `pkgutil --file-info` finds nothing for app bundles on current macOS, so this checks each
    /// third-party package whose install location could contain the app for the bundle's folder entry.
    /// Listing dozens of packages takes many seconds, so all of them are read once, side by side, and kept
    /// until an installer changes the receipts.
    func packages(containing url: URL) -> [String] {
        Self.index.packages(for: url.plainPath)
    }

    /// Fills the index ahead of time, so the first "Entfernen" doesn't wait for it.
    static func warmUp() { _ = index.packages(for: "/") }

    private static let index = Index()

    /// App path → packages that installed it. The lock also makes a second caller wait for the first one's work.
    private final class Index: @unchecked Sendable {
        private let lock = NSLock()
        private var stamp: Date?
        private var byApp: [String: [String]] = [:]

        func packages(for path: String) -> [String] {
            lock.withLock {
                let current = (try? FileManager.default.attributesOfItem(atPath: "/var/db/receipts"))?[.modificationDate] as? Date
                if stamp == nil || stamp != current {
                    byApp = PackageReceipts.readAll()
                    stamp = current ?? .distantPast
                }
                return byApp[path] ?? []
            }
        }
    }

    private static func readAll() -> [String: [String]] {
        let packages = run(["--pkgs"]).split(separator: "\n").map(String.init).filter { !$0.hasPrefix("com.apple.") }
        let results = Results(count: packages.count)
        DispatchQueue.concurrentPerform(iterations: packages.count) { index in
            let root = installRoot(fromPkgInfo: run(["--pkg-info", packages[index]]))
            let folders = run(["--files", packages[index], "--only-dirs"]).split(separator: "\n")
            results.set(index, appPaths(inFolders: folders, root: root))
        }
        var byApp: [String: [String]] = [:]
        for (package, apps) in zip(packages, results.values) {
            for app in apps { byApp[app, default: []].append(package) }
        }
        return byApp
    }

    /// The apps in a package's folder list, as full paths. Apps inside other apps are not listed.
    static func appPaths(inFolders folders: [Substring], root: URL) -> [String] {
        folders.filter { $0.hasSuffix(".app") && !$0.contains(".app/") }
            .map { root.appending(path: String($0)).standardizedFileURL.plainPath }
    }

    private final class Results: @unchecked Sendable {
        private let lock = NSLock()
        private(set) var values: [[String]]
        init(count: Int) { values = Array(repeating: [], count: count) }
        func set(_ index: Int, _ value: [String]) { lock.withLock { values[index] = value } }
    }

    func installedFiles(of package: String) -> [URL] {
        let root = Self.installRoot(fromPkgInfo: Self.run(["--pkg-info", package]))
        let files = Self.run(["--files", package, "--only-files"])
        return files.split(separator: "\n").map { root.appending(path: String($0)) }
    }

    /// Volume plus location from `pkgutil --pkg-info`; the file list is relative to it.
    static func installRoot(fromPkgInfo output: String) -> URL {
        var volume = "/", location = ""
        for line in output.split(separator: "\n") {
            if line.hasPrefix("volume: ") { volume = String(line.dropFirst("volume: ".count)) }
            if line.hasPrefix("location: ") { location = String(line.dropFirst("location: ".count)) }
        }
        return URL(filePath: volume).appending(path: location)
    }

    private static func run(_ arguments: [String]) -> String {
        let process = Process()
        process.executableURL = URL(filePath: "/usr/sbin/pkgutil")
        process.arguments = arguments
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice
        do { try process.run() } catch { return "" }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return String(decoding: data, as: UTF8.self)
    }
}
