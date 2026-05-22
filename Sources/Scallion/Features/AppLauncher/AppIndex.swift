import AppKit

/// Scans common Application directories and exposes a list of launchable apps.
@MainActor
final class AppIndex: ObservableObject {
    @Published private(set) var apps: [CommandItem] = []

    private let searchPaths: [URL] = {
        // Only top-level roots — the enumerator descends into subdirs (e.g.
        // /Applications/Utilities) by default. Listing both parent and child
        // would yield duplicates.
        let fm = FileManager.default
        var urls: [URL] = [
            URL(fileURLWithPath: "/Applications"),
            URL(fileURLWithPath: "/System/Applications"),
        ]
        if let home = fm.urls(for: .applicationDirectory, in: .userDomainMask).first {
            urls.append(home)
        }
        return urls
    }()

    private var iconCache: [URL: NSImage] = [:]

    func start() {
        Task.detached(priority: .userInitiated) { [weak self] in
            await self?.rescan()
        }
    }

    func rescan() async {
        let paths = self.searchPaths
        let urls: [URL] = await Task.detached(priority: .utility) {
            Self.scanApps(in: paths)
        }.value

        let items = urls.map { url -> CommandItem in
            let name = url.deletingPathExtension().lastPathComponent
            return CommandItem(
                id: "app:\(url.path)",
                title: name,
                subtitle: "Application",
                kind: .app(url: url),
                keywords: [name, url.lastPathComponent],
                tint: nil
            )
        }
        .sorted { $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending }

        self.apps = items
    }

    nonisolated private static func scanApps(in dirs: [URL]) -> [URL] {
        var found: [URL] = []
        var seenPath: Set<String> = []
        var seenBundleID: Set<String> = []
        let fm = FileManager.default
        for dir in dirs {
            guard fm.fileExists(atPath: dir.path) else { continue }
            guard let it = fm.enumerator(at: dir,
                                         includingPropertiesForKeys: [.isApplicationKey],
                                         options: [.skipsHiddenFiles, .skipsPackageDescendants]) else { continue }
            for case let url as URL in it {
                guard url.pathExtension == "app" else { continue }
                it.skipDescendants()

                // Resolve symlinks/aliases so /Applications/Utilities/X.app and
                // /System/Applications/Utilities/X.app collapse to one entry.
                let canonical = (try? URL(fileURLWithPath: url.path).resolvingSymlinksInPath().path) ?? url.path
                if !seenPath.insert(canonical).inserted { continue }

                if let bid = Bundle(url: url)?.bundleIdentifier,
                   !seenBundleID.insert(bid).inserted {
                    continue
                }
                found.append(url)
            }
        }
        return found
    }

    func icon(for url: URL) -> NSImage {
        if let cached = iconCache[url] { return cached }
        let img = NSWorkspace.shared.icon(forFile: url.path)
        img.size = NSSize(width: 64, height: 64)
        iconCache[url] = img
        return img
    }

    func launch(_ url: URL) {
        let cfg = NSWorkspace.OpenConfiguration()
        cfg.activates = true
        NSWorkspace.shared.openApplication(at: url, configuration: cfg) { _, err in
            if let err { NSLog("Launch failed: \(err)") }
        }
    }
}
