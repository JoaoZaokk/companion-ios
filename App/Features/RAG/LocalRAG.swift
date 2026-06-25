import Foundation
import NaturalLanguage

/// **On-device RAG** (private, offline, no model download). Embeds text with
/// Apple's `NLEmbedding`, stores `{chunk, source, vector}` locally as JSON, and
/// retrieves by cosine similarity. This is the companion's **memory**: captured
/// ideas / meeting notes get indexed here and recalled in conversation.
///
/// One consistent embedder is chosen at init (sentence embeddings if available,
/// else averaged word embeddings) so all vectors live in the same space.
final class LocalRAG: @unchecked Sendable {
    static let shared = LocalRAG()

    struct Entry: Codable { var text: String; var source: String; var vector: [Double] }

    private enum Mode { case sentence(NLEmbedding), word(NLEmbedding), none }
    private let mode: Mode
    private let lock = NSLock()
    private var store: [Entry] = []
    private let url: URL

    var isAvailable: Bool { if case .none = mode { return false }; return true }
    var count: Int { lock.withLock { store.count } }

    init() {
        if let e = NLEmbedding.sentenceEmbedding(for: .portuguese) ?? NLEmbedding.sentenceEmbedding(for: .english) {
            mode = .sentence(e)
        } else if let e = NLEmbedding.wordEmbedding(for: .portuguese) ?? NLEmbedding.wordEmbedding(for: .english) {
            mode = .word(e)
        } else {
            mode = .none
        }
        let dir = (try? FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask,
                                                appropriateFor: nil, create: true))
            ?? URL(fileURLWithPath: NSTemporaryDirectory())
        url = dir.appendingPathComponent("companion-rag.json")
        load()
    }

    // MARK: - Index / query (call off the main thread)

    /// Splits `text` into chunks, embeds each, and stores them under `source`.
    func index(_ text: String, source: String) {
        let entries: [Entry] = Self.chunks(text).compactMap { c in
            guard let v = embed(c) else { return nil }
            return Entry(text: c, source: source, vector: v)
        }
        guard !entries.isEmpty else { return }
        lock.withLock { store.append(contentsOf: entries); persist() }
    }

    /// Top-`k` chunks most similar to `q`.
    func query(_ q: String, topK: Int = 4) -> [Entry] {
        guard let qv = embed(q) else { return [] }
        let snapshot = lock.withLock { store }
        guard !snapshot.isEmpty else { return [] }
        return snapshot
            .map { ($0, Self.cosine(qv, $0.vector)) }
            .filter { $0.1 > 0.25 }                 // drop weak matches
            .sorted { $0.1 > $1.1 }
            .prefix(topK)
            .map { $0.0 }
    }

    func clear() { lock.withLock { store = []; persist() } }

    // MARK: - Embedding

    private func embed(_ s: String) -> [Double]? {
        let t = s.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty else { return nil }
        switch mode {
        case .sentence(let e): return e.vector(for: t)
        case .word(let e):     return Self.averagedWordVector(t, e)
        case .none:            return nil
        }
    }

    private static func averagedWordVector(_ s: String, _ e: NLEmbedding) -> [Double]? {
        var sum: [Double] = []; var n = 0
        for w in s.lowercased().split(whereSeparator: { !$0.isLetter && !$0.isNumber }).map(String.init) {
            guard let v = e.vector(for: w) else { continue }
            if sum.isEmpty { sum = v } else { for i in sum.indices { sum[i] += v[i] } }
            n += 1
        }
        guard n > 0 else { return nil }
        return sum.map { $0 / Double(n) }
    }

    // MARK: - Helpers

    /// Sentence-ish chunks (merged to ~a few sentences each) for decent recall.
    private static func chunks(_ text: String) -> [String] {
        var out: [String] = []
        let tok = NLTokenizer(unit: .sentence)
        tok.string = text
        var buf = ""
        tok.enumerateTokens(in: text.startIndex..<text.endIndex) { range, _ in
            let s = String(text[range]).trimmingCharacters(in: .whitespacesAndNewlines)
            if !s.isEmpty { buf += (buf.isEmpty ? "" : " ") + s }
            if buf.count > 240 { out.append(buf); buf = "" }
            return true
        }
        if !buf.isEmpty { out.append(buf) }
        return out.isEmpty ? [text] : out
    }

    private static func cosine(_ a: [Double], _ b: [Double]) -> Double {
        guard a.count == b.count, !a.isEmpty else { return 0 }
        var dot = 0.0, na = 0.0, nb = 0.0
        for i in a.indices { dot += a[i] * b[i]; na += a[i] * a[i]; nb += b[i] * b[i] }
        guard na > 0, nb > 0 else { return 0 }
        return dot / (na.squareRoot() * nb.squareRoot())
    }

    // MARK: - Persistence (JSON)

    private func persist() {
        if let d = try? JSONEncoder().encode(store) { try? d.write(to: url) }
    }
    private func load() {
        if let d = try? Data(contentsOf: url),
           let s = try? JSONDecoder().decode([Entry].self, from: d) { store = s }
    }
}
