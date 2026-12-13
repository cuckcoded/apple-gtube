import AppKit
import GTubeCore
import SwiftUI

/// Thumbnail/avatar loading with an in-memory cache, at most 8 at a time.
@MainActor
final class ImageLoader {
    static let shared = ImageLoader()
    private var cache: [String: NSImage] = [:]
    /// Insertion order and decoded bytes, to cap the cache by decoded size.
    private var order: [String] = []
    private var costs: [String: Int] = [:]
    private var totalCost = 0
    static let maxCost = 256 << 20
    private var pending: [String: [(NSImage) -> Void]] = [:]
    private var running = 0
    private var queue: [String] = []

    func cached(_ url: String) -> NSImage? { cache[url] }

    func load(_ url: String, _ done: @escaping (NSImage) -> Void) {
        if url.isEmpty { return }
        if let img = cache[url] {
            done(img)
            return
        }
        if pending[url] != nil {
            pending[url]!.append(done)
            return
        }
        pending[url] = [done]
        queue.append(url)
        pump()
    }

    private func pump() {
        while running < 8, !queue.isEmpty {
            let url = queue.removeLast()
            running += 1
            Task {
                let img = await Self.fetch(url)
                running -= 1
                let callbacks = pending.removeValue(forKey: url) ?? []
                if let img {
                    store(url, img)
                    for c in callbacks { c(img) }
                }
                pump()
            }
        }
    }

    private func store(_ url: String, _ img: NSImage) {
        let rep = img.representations.first
        let px = max(rep?.pixelsWide ?? 0, Int(img.size.width)) * max(rep?.pixelsHigh ?? 0, Int(img.size.height))
        let cost = max(px * 4, 1)
        if cache[url] == nil { order.append(url) } else { totalCost -= costs[url] ?? 0 }
        cache[url] = img
        costs[url] = cost
        totalCost += cost
        // Oldest first, until under the cap (always keeping the newest).
        var drop = 0
        while totalCost > Self.maxCost && drop < order.count - 1 {
            let u = order[drop]
            totalCost -= costs.removeValue(forKey: u) ?? 0
            cache[u] = nil
            drop += 1
        }
        if drop > 0 { order.removeFirst(drop) }
    }

    /// Drops `urls` from the cache (big images only needed for a while).
    func forget(_ urls: [String]) {
        let gone = Set(urls.filter { cache[$0] != nil })
        if gone.isEmpty { return }
        for u in gone {
            cache[u] = nil
            totalCost -= costs.removeValue(forKey: u) ?? 0
        }
        order.removeAll { gone.contains($0) }
    }

    nonisolated static func fetch(_ url: String) async -> NSImage? {
        guard let r = try? await Client.shared.get(url), (200..<300).contains(r.1.statusCode) else { return nil }
        return NSImage(data: r.0)
    }
}

/// An image from the web, filling its frame (or fitting into it).
struct RemoteImage: View {
    let url: String?
    var contentMode: ContentMode = .fill
    var placeholder = true
    @State private var image: NSImage?
    @State private var loadedURL: String?
    /// The URL asked for last (state, so late callbacks see the current one).
    @State private var wantedURL: String?

    var body: some View {
        ZStack {
            if let image, loadedURL == url {
                Image(nsImage: image)
                    .resizable()
                    .aspectRatio(contentMode: contentMode)
            } else {
                Rectangle().fill(placeholder ? Color.secondary.opacity(0.15) : Color.clear)
            }
        }
        .onAppear(perform: load)
        .onChange(of: url) { _, _ in load() }
    }

    private func load() {
        wantedURL = url
        guard let url, !url.isEmpty else {
            image = nil
            loadedURL = nil
            return
        }
        if loadedURL == url && image != nil { return }
        if let c = ImageLoader.shared.cached(url) {
            image = c
            loadedURL = url
            return
        }
        ImageLoader.shared.load(url) { img in
            if wantedURL == url {
                image = img
                loadedURL = url
            }
        }
    }
}

/// A round avatar: the picture, or the initials of `name`.
struct Avatar: View {
    let url: String?
    let name: String?
    var size: CGFloat = 36

    var body: some View {
        ZStack {
            Circle().fill(Color.accentColor.opacity(0.35))
            if let n = name, let c = n.trimmingCharacters(in: .whitespaces).trimmingCharacters(in: CharacterSet(charactersIn: "@")).first {
                Text(String(c).uppercased()).font(.system(size: size * 0.45, weight: .semibold)).foregroundStyle(.white)
            } else {
                Image(systemName: "person.fill").font(.system(size: size * 0.45)).foregroundStyle(.white)
            }
            if let url, !url.isEmpty {
                RemoteImage(url: url, placeholder: false).clipShape(Circle())
            }
        }
        .frame(width: size, height: size)
        .clipShape(Circle())
    }
}
