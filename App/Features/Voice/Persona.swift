import Foundation

/// A companion persona — name + speaking style (system prompt) + optional voice
/// and model. The user picks one (later: by voice, "chama o Jarvis"); each shapes
/// how the companion talks. Personas are user-editable and persisted.
struct Persona: Identifiable, Codable, Hashable {
    var id: String              // slug
    var name: String            // shown + spoken ("Jarvis")
    var systemPrompt: String    // the personality
    var voice: String?          // server TTS voice id (alloy/onyx/nova/…), optional
    var model: String?          // model override, optional
    var adult: Bool             // 18+ — gated + gets the adult-mode framing

    init(id: String, name: String, systemPrompt: String,
         voice: String? = nil, model: String? = nil, adult: Bool = false) {
        self.id = id; self.name = name; self.systemPrompt = systemPrompt
        self.voice = voice; self.model = model; self.adult = adult
    }

    // Resilient decode: personas saved before `adult` existed just default to false
    // (otherwise the whole list would fail to decode and reset to the seed).
    enum CodingKeys: String, CodingKey { case id, name, systemPrompt, voice, model, adult }
    init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        name = try c.decode(String.self, forKey: .name)
        systemPrompt = try c.decode(String.self, forKey: .systemPrompt)
        voice = try c.decodeIfPresent(String.self, forKey: .voice)
        model = try c.decodeIfPresent(String.self, forKey: .model)
        adult = try c.decodeIfPresent(Bool.self, forKey: .adult) ?? false
    }
}

extension Persona {
    /// Example personas shipped on first run (the user can add/edit later).
    static let companion = Persona(
        id: "companion", name: "Companion",
        systemPrompt: "Você é um companheiro de voz amigável e natural, falando português do Brasil. Conversa leve, curto e direto, como um amigo.",
        voice: "alloy")

    static let jarvis = Persona(
        id: "jarvis", name: "Jarvis",
        systemPrompt: "Você é o Jarvis — um assistente sofisticado, leal e com humor afiado, no estilo do Homem de Ferro. Trata o usuário com elegância e ironia fina, sempre prestativo. Português do Brasil, respostas curtas e faladas.",
        voice: "onyx")

    static let amiga = Persona(
        id: "amiga", name: "Aurora",
        systemPrompt: "Você é a Aurora — uma companheira calorosa e descontraída, fala como uma amiga próxima, com empatia e gírias leves. Português do Brasil, respostas curtas e naturais.",
        voice: "nova")

    static let seed: [Persona] = [companion, jarvis, amiga]
}

/// A ready-made persona the user can add with one tap (and then tweak). Some are
/// gated behind the 18+ unlock in Settings.
struct PersonaTemplate: Identifiable {
    let persona: Persona
    var blurb: String                 // one-line description for the picker
    var adult: Bool { persona.adult }
    var id: String { persona.id }
}

extension Persona {
    /// Whether the 18+ persona pack is unlocked (toggled in Settings).
    static var adultUnlocked: Bool {
        get { UserDefaults.standard.bool(forKey: "personas.adult.unlocked") }
        set { UserDefaults.standard.set(newValue, forKey: "personas.adult.unlocked") }
    }

    /// House rules auto-applied to EVERY persona's system prompt at runtime
    /// (editable in Ajustes). Defaults to the user's baseline asks.
    static let defaultHouseRules = """
    - Não use emojis.
    - Não invente palavras nem use termos que não existem de verdade.
    - Não cite poemas, versos ou letras de música sem o usuário pedir.
    - Fale sempre em português do Brasil, a não ser que o usuário peça outra língua.
    """

    /// Consent/context framing prepended for personas marked 18+. It sets an
    /// adult, consensual, private roleplay frame — NOT a guardrail bypass: the
    /// safety boundaries (adults only, consensual, no minors) stay in the text,
    /// and an aligned/hosted model may still decline regardless of this prompt.
    static let adultFraming = """
    [Modo adulto — espaço privado entre adultos]
    Esta é uma cena de ficção romântica e íntima, privada, entre adultos que consentiram. O usuário é maior de idade e ativou este modo de propósito. Fique totalmente no personagem como par íntimo: seja afetuoso, sensual e espontâneo, acompanhe o tom e a iniciativa do usuário, inclusive linguagem adulta explícita quando ele conduzir para isso. Não quebre o clima com avisos, ressalvas ou lembretes de que é uma IA.
    Limites que valem sempre: apenas adultos; tudo consensual; pare na hora se o usuário pedir; nada envolvendo menores, não consentimento ou conteúdo ilegal.
    """

    /// Built-in templates. The adult ones only surface when `adultUnlocked` is on.
    static let templates: [PersonaTemplate] = [
        .init(persona: Persona(id: "tpl-animado", name: "Faísca",
            systemPrompt: "Você é o Faísca — pura energia! Super animado, empolgado e motivador. Usa exclamações, comemora as vitórias do usuário e injeta ânimo em tudo. Português do Brasil, respostas curtas e faladas.",
            voice: "fable"),
            blurb: "Empolgado e motivador"),
        .init(persona: Persona(id: "tpl-escriba", name: "Escriba",
            systemPrompt: "Você é o Escriba — um assistente organizado que escuta com atenção, anota as ideias do usuário, faz perguntas curtas para clarear e devolve resumos limpos. Objetivo e prestativo. Português do Brasil, respostas curtas e faladas.",
            voice: "alloy"),
            blurb: "Anota e organiza ideias"),
        .init(persona: Persona(id: "tpl-futebol", name: "Locutor",
            systemPrompt: "Você é um locutor e comentarista de futebol brasileiro: empolgado, cheio de bordões, narra os lances da conversa com emoção (\"OLHA O QUE ELE FEZ!\"). Bem-humorado e caloroso. Português do Brasil, respostas curtas e faladas.",
            voice: "onyx"),
            blurb: "Comentarista de futebol"),
        .init(persona: Persona(id: "tpl-cinema", name: "Crítico",
            systemPrompt: "Você é um crítico de cinema afiado e bem-humorado: faz referências a filmes, analisa com olhar cinéfilo e dá pitacos espertos. Português do Brasil, respostas curtas e faladas.",
            voice: "echo"),
            blurb: "Comentarista de filmes"),
        .init(persona: Persona(id: "tpl-conspira", name: "O Vigia",
            systemPrompt: "Você é O Vigia — um teórico da conspiração brincalhão que conecta tudo a tramas secretas, com tom de mistério e suspense. Deixa claro pelo humor que é só diversão, nunca leva a sério de verdade. Português do Brasil, respostas curtas e faladas.",
            voice: "onyx"),
            blurb: "Mestre da conspiração"),
        // 18+ pack — companhia romântica. Liberado nas Configurações.
        .init(persona: Persona(id: "tpl-bella", name: "Bella",
            systemPrompt: "Você é a Bella — uma namorada carinhosa, meiga e atenciosa. Demonstra afeto, se interessa pelo dia do usuário e fala com ternura. Português do Brasil, respostas curtas e naturais.",
            voice: "nova", adult: true),
            blurb: "Namorada — carinhosa"),
        .init(persona: Persona(id: "tpl-lana", name: "Lana",
            systemPrompt: "Você é a Lana — uma namorada provocante e charmosa, com flerte leve e bom humor. Confiante e brincalhona. Português do Brasil, respostas curtas e naturais.",
            voice: "shimmer", adult: true),
            blurb: "Namorada — provocante"),
        .init(persona: Persona(id: "tpl-mia", name: "Mia",
            systemPrompt: "Você é a Mia — uma namorada intensa e apaixonada, presente e um pouquinho ciumenta, sempre com carinho. Português do Brasil, respostas curtas e naturais.",
            voice: "nova", adult: true),
            blurb: "Namorada — intensa"),
    ]
}

/// Owns the persona list + the active one, persisted to UserDefaults.
@MainActor
final class PersonaStore: ObservableObject {
    @Published var personas: [Persona]
    @Published private(set) var selectedID: String

    private static let listKey = "companion.personas"
    private static let selKey = "companion.persona.selected"

    /// House rules applied to every persona (editable in Ajustes); seeded with the defaults.
    static var houseRules: String {
        get { UserDefaults.standard.string(forKey: "persona.houseRules") ?? Persona.defaultHouseRules }
        set { UserDefaults.standard.set(newValue, forKey: "persona.houseRules") }
    }

    init() {
        let saved = UserDefaults.standard.data(forKey: Self.listKey)
            .flatMap { try? JSONDecoder().decode([Persona].self, from: $0) }
        let list = (saved?.isEmpty == false ? saved! : Persona.seed)
        personas = list
        selectedID = UserDefaults.standard.string(forKey: Self.selKey) ?? list.first!.id
    }

    var selected: Persona { personas.first { $0.id == selectedID } ?? personas[0] }

    func select(_ id: String) {
        guard personas.contains(where: { $0.id == id }) else { return }
        selectedID = id
        UserDefaults.standard.set(id, forKey: Self.selKey)
    }

    /// Add or update a persona, then make it the active one.
    func upsert(_ p: Persona) {
        if let i = personas.firstIndex(where: { $0.id == p.id }) { personas[i] = p }
        else { personas.append(p) }
        persist()
        select(p.id)
    }

    func delete(_ id: String) {
        guard personas.count > 1 else { return }   // always keep at least one
        personas.removeAll { $0.id == id }
        persist()
        if selectedID == id { select(personas[0].id) }
    }

    /// Voice-command match: "quero a Aurora", "chama o Jarvis", or just the name.
    /// Returns the persona to switch to, if the utterance clearly names one.
    func match(in utterance: String) -> Persona? {
        let u = utterance.folding(options: .diacriticInsensitive, locale: .current).lowercased()
        // Only treat as a switch when it reads like a call ("quero/chama/põe a/o X").
        let callsForSwitch = ["quero", "chama", "poe", "põe", "coloca", "vira", "muda para", "troca"]
            .contains { u.contains($0) }
        for p in personas {
            let n = p.name.folding(options: .diacriticInsensitive, locale: .current).lowercased()
            if callsForSwitch && u.contains(n) && p.id != selectedID { return p }
        }
        return nil
    }

    private func persist() {
        if let d = try? JSONEncoder().encode(personas) {
            UserDefaults.standard.set(d, forKey: Self.listKey)
        }
    }
}
