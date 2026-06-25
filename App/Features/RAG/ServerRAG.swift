import Foundation
import OpenWebUIKit

/// Optional **server-side RAG** backend. When enabled (`voice.rag.server`),
/// captured transcripts are pushed into a "Companion" Knowledge Base on the
/// user's Open WebUI — so memory is shared across devices and the server does
/// the retrieval (referenced as a collection in the conversation completions).
@MainActor
final class ServerRAG {
    static let shared = ServerRAG()

    static let kbName = "Companion — Memória"
    static var enabled: Bool { UserDefaults.standard.bool(forKey: "voice.rag.server") }

    private(set) var cachedID: String?

    /// Find-or-create the Companion KB; returns its id (cached).
    @discardableResult
    func knowledgeID(_ client: OpenWebUIClient) async -> String? {
        if let id = cachedID { return id }
        do {
            if let existing = try await client.knowledgeBases().first(where: { $0.name == Self.kbName }) {
                cachedID = existing.id
            } else {
                cachedID = try await client.createKnowledge(name: Self.kbName,
                                                            description: "Memória do companheiro de voz").id
            }
        } catch { return nil }
        return cachedID
    }

    /// Upload a transcript as a file and add it to the Companion KB (best-effort).
    func push(_ text: String, title: String, client: OpenWebUIClient) async {
        guard Self.enabled, !text.isEmpty, let kb = await knowledgeID(client) else { return }
        let safe = title.replacingOccurrences(of: "/", with: "-").prefix(50)
        do {
            let file = try await client.uploadFile(data: Data(text.utf8),
                                                   filename: "\(safe).txt", mime: "text/plain")
            try await client.addFileToKnowledge(kb, fileID: file.id)
        } catch { /* best-effort — on-device RAG still has it */ }
    }
}
