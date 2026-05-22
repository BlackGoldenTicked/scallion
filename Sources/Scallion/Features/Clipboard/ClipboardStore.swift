import AppKit
import SwiftUI

struct ClipboardEntry: Identifiable, Codable, Equatable {
    enum Payload: Codable, Equatable {
        case text(String)
        case image(filename: String)   // image saved on disk
    }
    enum Kind: String, Codable { case text, image, link, color }

    var id: UUID
    var createdAt: Date
    var sourceApp: String?
    var sourceBundleID: String?
    var preview: String
    var payload: Payload
    /// Cached classification (computed once at creation/decode so list rendering
    /// doesn't re-run URL/color regex per row).
    var kind: Kind

    enum CodingKeys: String, CodingKey {
        case id, createdAt, sourceApp, sourceBundleID, preview, payload, kind
    }

    init(id: UUID, createdAt: Date, sourceApp: String?, sourceBundleID: String?,
         preview: String, payload: Payload) {
        self.id = id
        self.createdAt = createdAt
        self.sourceApp = sourceApp
        self.sourceBundleID = sourceBundleID
        self.preview = preview
        self.payload = payload
        self.kind = ClipboardEntry.classify(payload)
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id            = try c.decode(UUID.self,    forKey: .id)
        createdAt     = try c.decode(Date.self,    forKey: .createdAt)
        sourceApp     = try c.decodeIfPresent(String.self, forKey: .sourceApp)
        sourceBundleID = try c.decodeIfPresent(String.self, forKey: .sourceBundleID)
        preview       = try c.decode(String.self,  forKey: .preview)
        payload       = try c.decode(Payload.self, forKey: .payload)
        if let stored = try? c.decode(Kind.self, forKey: .kind) {
            kind = stored
        } else {
            kind = ClipboardEntry.classify(payload)
        }
    }

    static func classify(_ payload: Payload) -> Kind {
        switch payload {
        case .image: return .image
        case .text(let s):
            // Cheap guard: long strings or strings with whitespace are
            // virtually never a URL or color literal.
            if s.count > 2048 { return .text }
            let trimmed = s.trimmingCharacters(in: .whitespacesAndNewlines)
            if isURL(trimmed) { return .link }
            if isColor(trimmed) { return .color }
            return .text
        }
    }

    /// Parses the color when kind == .color. Done on demand (only when the
    /// row is selected/shown in detail), not per row in the list.
    var colorValue: NSColor? {
        guard kind == .color, case .text(let s) = payload else { return nil }
        return ClipboardEntry.parseColor(s.trimmingCharacters(in: .whitespacesAndNewlines))
    }

    static func isURL(_ s: String) -> Bool {
        guard s.count <= 2048, !s.contains(" "), !s.contains("\n") else { return false }
        let lower = s.lowercased()
        if lower.hasPrefix("http://") || lower.hasPrefix("https://") || lower.hasPrefix("ftp://") {
            return URL(string: s) != nil
        }
        return false
    }

    static func isColor(_ s: String) -> Bool { parseColor(s) != nil }

    static func parseColor(_ s: String) -> NSColor? {
        // #RGB / #RRGGBB / #RRGGBBAA
        if s.hasPrefix("#") {
            let hex = String(s.dropFirst())
            guard hex.allSatisfy({ $0.isHexDigit }) else { return nil }
            var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 1
            switch hex.count {
            case 3:
                let chars = Array(hex)
                r = CGFloat(Int(String(chars[0]), radix: 16)!) / 15
                g = CGFloat(Int(String(chars[1]), radix: 16)!) / 15
                b = CGFloat(Int(String(chars[2]), radix: 16)!) / 15
            case 6, 8:
                guard let v = UInt64(hex, radix: 16) else { return nil }
                if hex.count == 6 {
                    r = CGFloat((v >> 16) & 0xff) / 255
                    g = CGFloat((v >> 8) & 0xff) / 255
                    b = CGFloat(v & 0xff) / 255
                } else {
                    r = CGFloat((v >> 24) & 0xff) / 255
                    g = CGFloat((v >> 16) & 0xff) / 255
                    b = CGFloat((v >> 8) & 0xff) / 255
                    a = CGFloat(v & 0xff) / 255
                }
            default: return nil
            }
            return NSColor(red: r, green: g, blue: b, alpha: a)
        }
        // rgb(r,g,b) / rgba(r,g,b,a)
        let lower = s.lowercased()
        if lower.hasPrefix("rgb(") || lower.hasPrefix("rgba(") {
            guard let open = s.firstIndex(of: "("), let close = s.firstIndex(of: ")") else { return nil }
            let body = s[s.index(after: open)..<close]
            let parts = body.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }
            guard parts.count == 3 || parts.count == 4 else { return nil }
            guard let r = Double(parts[0]), let g = Double(parts[1]), let b = Double(parts[2]) else { return nil }
            let a = parts.count == 4 ? (Double(parts[3]) ?? 1) : 1
            return NSColor(red: r/255, green: g/255, blue: b/255, alpha: a)
        }
        return nil
    }
}

/// Polls NSPasteboard for changes and persists a rolling history.
@MainActor
final class ClipboardStore: ObservableObject {
    @Published private(set) var entries: [ClipboardEntry] = []

    private let pasteboard = NSPasteboard.general
    private var lastChange: Int = -1
    private var timer: Timer?
    private let fm = FileManager.default
    private let storeURL: URL
    private let imagesDir: URL

    /// Background queue dedicated to JSON encode + disk write. Keeps the
    /// main thread responsive even with very large histories.
    private let ioQueue = DispatchQueue(label: "scallion.clipboard.io",
                                        qos: .utility)
    /// Pending-save state. We coalesce bursts of writes — only the most
    /// recent snapshot is persisted, ~400ms after the last mutation.
    private var saveScheduled = false
    private let saveDebounceMs: Int = 400

    init() {
        let support = try! Self.appSupportDir()
        self.storeURL = support.appendingPathComponent("clipboard.json")
        self.imagesDir = support.appendingPathComponent("clipboard-images", isDirectory: true)
        try? fm.createDirectory(at: imagesDir, withIntermediateDirectories: true)
        load()
    }

    func start() {
        lastChange = pasteboard.changeCount
        timer = Timer.scheduledTimer(withTimeInterval: 0.6, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.poll() }
        }
        RunLoop.main.add(timer!, forMode: .common)
    }

    private func poll() {
        let cc = pasteboard.changeCount
        guard cc != lastChange else { return }
        lastChange = cc
        capture()
    }

    private func capture() {
        let front = NSWorkspace.shared.frontmostApplication
        let frontName = front?.localizedName
        let frontBID  = front?.bundleIdentifier
        // Skip our own copies.
        if frontName == Bundle.main.bundleIdentifier ||
           frontName == "Scallion" { return }

        if let img = pasteboard.readObjects(forClasses: [NSImage.self], options: nil)?.first as? NSImage,
           let tiff = img.tiffRepresentation,
           let bmp = NSBitmapImageRep(data: tiff),
           let png = bmp.representation(using: .png, properties: [:]) {
            let name = "\(UUID().uuidString).png"
            let url = imagesDir.appendingPathComponent(name)
            try? png.write(to: url)
            let entry = ClipboardEntry(
                id: UUID(),
                createdAt: Date(),
                sourceApp: frontName,
                sourceBundleID: frontBID,
                preview: "Image (\(Int(img.size.width))×\(Int(img.size.height)))",
                payload: .image(filename: name)
            )
            insert(entry)
            return
        }

        if let s = pasteboard.string(forType: .string), !s.isEmpty {
            // Dedup: if same as latest text, skip.
            if case .text(let prev) = entries.first?.payload, prev == s { return }
            let entry = ClipboardEntry(
                id: UUID(),
                createdAt: Date(),
                sourceApp: frontName,
                sourceBundleID: frontBID,
                preview: String(s.prefix(200)),
                payload: .text(s)
            )
            insert(entry)
        }
    }

    private func insert(_ e: ClipboardEntry) {
        // History is unbounded by design — newest entry goes to the front.
        entries.insert(e, at: 0)
        scheduleSave()
    }

    func remove(_ id: UUID) {
        if let i = entries.firstIndex(where: { $0.id == id }) {
            if case .image(let fn) = entries[i].payload {
                try? fm.removeItem(at: imagesDir.appendingPathComponent(fn))
            }
            entries.remove(at: i)
            scheduleSave()
        }
    }

    func clearAll() {
        for e in entries {
            if case .image(let fn) = e.payload {
                try? fm.removeItem(at: imagesDir.appendingPathComponent(fn))
            }
        }
        entries.removeAll()
        scheduleSave()
    }

    /// Write back to pasteboard. We bump our own changeCount tracker to
    /// avoid re-recording our own write.
    func copyToPasteboard(_ e: ClipboardEntry) {
        pasteboard.clearContents()
        switch e.payload {
        case .text(let s):
            pasteboard.setString(s, forType: .string)
        case .image(let fn):
            let url = imagesDir.appendingPathComponent(fn)
            if let img = NSImage(contentsOf: url) {
                pasteboard.writeObjects([img])
            }
        }
        lastChange = pasteboard.changeCount
    }

    func imageURL(for filename: String) -> URL {
        imagesDir.appendingPathComponent(filename)
    }

    // MARK: - Persistence

    /// Coalesce rapid mutations into a single background write.
    private func scheduleSave() {
        guard !saveScheduled else { return }
        saveScheduled = true
        let when = DispatchTime.now() + .milliseconds(saveDebounceMs)
        ioQueue.asyncAfter(deadline: when) { [weak self] in
            guard let self else { return }
            // Snapshot the entries array on main, then encode/write off-thread.
            DispatchQueue.main.async {
                self.saveScheduled = false
                let snapshot = self.entries
                self.ioQueue.async {
                    Self.writeAtomically(snapshot, to: self.storeURL)
                }
            }
        }
    }

    nonisolated private static func writeAtomically(_ entries: [ClipboardEntry], to url: URL) {
        do {
            let data = try JSONEncoder().encode(entries)
            try data.write(to: url, options: .atomic)
        } catch {
            NSLog("Clipboard save failed: \(error)")
        }
    }

    private func load() {
        guard let data = try? Data(contentsOf: storeURL),
              let parsed = try? JSONDecoder().decode([ClipboardEntry].self, from: data) else { return }
        self.entries = parsed
    }

    /// `~/Library/Application Support/Scallion`. Auto-migrates the previous
    /// "Quickbar" directory the first time it's found so existing history is
    /// preserved across the rename.
    static func appSupportDir() throws -> URL {
        let fm = FileManager.default
        let base = try fm.url(for: .applicationSupportDirectory,
                              in: .userDomainMask,
                              appropriateFor: nil,
                              create: true)
        let dir = base.appendingPathComponent("Scallion", isDirectory: true)
        if !fm.fileExists(atPath: dir.path) {
            let legacy = base.appendingPathComponent("Quickbar", isDirectory: true)
            if fm.fileExists(atPath: legacy.path) {
                try? fm.moveItem(at: legacy, to: dir)
            }
        }
        try fm.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }
}
