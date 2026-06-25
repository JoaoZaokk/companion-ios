# Companion — design doc

> **Working name: "Companion"** (placeholder — the app name is the user's call;
> in-app *personas* like Jarvis / Friday / "Fulana" are configured by the user).
> App #2 of the two-app project. Reuses the `OpenWebUIKit` core (and a voice stack
> extracted from app #1, `OpenWebUI-iOS`). 100% native Swift (iOS 17+ now, macOS
> later, Windows much later).

## Vision

A **voice-first conversational companion** that talks like a real person — a
configurable friend / assistant / companion. You speak naturally; it answers
fast enough to feel alive (and tolerates slow GPUs because generation is async:
you tap to listen and keep doing your thing). It talks to the user's **own
self-hosted models** (via Open WebUI), so there's no external judgment and full
data control.

Latency philosophy: **slow but free GPUs are fine.** A 3–4 s reply is acceptable
when the interaction is "say something, keep living, hear the answer when it
lands." Design every flow around that, not around sub-second turn-taking.

## Pillars

### 1. Personas (configurable, voice-switchable)
- A persona = **name + voice + speaking style (system prompt) + optional model**.
- Multiple personas; switch by **voice** ("quero a *Fulana*", "chama o *Jarvis*")
  by detecting the name/intent in the transcript, plus a manual picker.
- Switching swaps the system prompt **and** the TTS voice live.

### 2. Natural voice conversation (reuses app #1's voice engine)
- Hands-free **listen → think → speak** loop, **barge-in** (talk over it to
  interrupt), proximity routing (speaker vs earpiece), and STT/TTS on
  **native iOS / on-device (Whisper / PocketTTS) / the server**.
- This is already built in app #1 and will be **extracted into a shared
  `VoiceKit` package** (see Architecture).

### 3. Companion mode — context from *your* words + web search (NOT screen capture)
- The app **does not watch your screen or capture other apps' audio** (iOS
  sandbox forbids it). Instead: you **declare a topic** ("tô vendo o jogo do
  Brasil") and it reacts to **what you say**, pulling fresh context with
  **web search** (already wired: `features:{web_search:true}`).
- Example: you yell "Vini Júnior filha da puta" → it infers Brazil/football/now →
  web-searches recent news → "pois é, ele perdeu aquela na cara do gol".
- **Honest limit:** web search is fresh to *minutes/hours*, not second-by-second.
  True live commentary needs a **live data feed** (a sports API) — a later phase.

### 4. Ambient idea capture → RAG
- The "talk to yourself" use case: you ramble while gaming/living; **ideas get
  captured** for a future RAG so you never lose a thought (the "Notion nobody
  uses" problem).
- **Not literally 24/7** — a **session you turn on** ("modo jogo / sessão"),
  active for the duration (a match, a movie). Continuous listening with
  **transparent STT session restarts** (native recognition caps ~1 min/session).

### 5. Meeting mode + RAG (txt **and** vectors)
- Record a meeting → transcribe long-form → notes. Save **both** the plain TXT
  **and** the generated vectors. Two retrieval backends, can ship both:
  - **Server RAG (v1, easy):** transcript → upload as a file to an Open WebUI
    **Knowledge Base** → server embeds/vectorizes → query via RAG. (KB attach +
    RAG already wired in app #1.) You keep the TXT; vectors live on the server.
  - **On-device RAG (private/offline):** chunk → embed **on-device** with Apple's
    **`NLContextualEmbedding`** (iOS 17+, native, *no model download*) → store
    `{chunk, vector}` in local SQLite → query by embedding the question + cosine
    similarity locally. Saves **TXT + vectors locally**, fully private/offline.
    (Retrieval quality < a big server embedder, but great for meeting notes.)

### 6. Private / sensitive (18+) mode
- Some users want judgment-free, explicit conversation with **their own** model.
  The engineering need is **privacy**, not the content (which lives on the user's
  infra, never ours):
  - **Local, encrypted** storage for these chats; **Face ID / passcode** gate.
  - Per-conversation **"não gravar / não enviar ao RAG"** toggle (opt-in capture).
  - Clear visual mode so it's never mixed with normal/captured conversations.

## Architecture

```
Companion (app #2, this repo)
├─ depends on  OpenWebUIKit   (pure Foundation: auth, models, chat+SSE, files,
│                              audio, images, knowledge bases, persistence)
├─ depends on  VoiceKit       (NEW shared package — extracted from app #1:
│                              VoiceConversation, VoiceInputManager,
│                              SpeechManager, BargeInMonitor; AVFoundation/Speech)
└─ app-specific layers:
   ├─ PersonaStore            personas (name/voice/prompt/model), voice-switch
   ├─ SessionContext          declared topic + injected context + web-search flag
   ├─ CaptureEngine           ambient/session listening → idea extraction
   ├─ RAG
   │   ├─ ServerRAG           Open WebUI Knowledge Base (reuses OpenWebUIKit)
   │   └─ LocalRAG            NLContextualEmbedding + local vector store (SQLite)
   └─ Privacy                 encrypted local store + Face ID + capture opt-in
```

**Reuse strategy.** `OpenWebUIKit` already exists in app #1's repo. Two options,
to decide:
- **Now (fast):** reference both packages by **relative path**
  (`../OpenWebUI-iOS/OpenWebUIKit`, and a new `VoiceKit`).
- **Soon (clean):** extract `OpenWebUIKit` + `VoiceKit` into their **own repos**
  (or one "kit" repo) that both apps depend on via SPM. Recommended once app #2
  is real, so the two apps don't fight over one repo.

The voice stack (`VoiceConversation` etc.) currently lives in app #1's `App/`.
**Phase 0 extracts it into `VoiceKit`** so both apps share it.

## iOS realities & decisions (honest)

| Topic | Reality | Decision |
|---|---|---|
| Ambient listening | Background mic needs the `audio` background mode + active session; battery cost; native STT caps ~1 min | A **session you toggle** (not 24/7); auto-restart STT transparently; show a clear "ouvindo" state |
| "Watching with you" | Can't capture other apps' screen/audio (sandbox) | **Context from your speech + web search**, not capture |
| Live sports freshness | Web search ≈ minutes/hours fresh | Good enough for v1; add a **live data feed** later |
| Mac app | SwiftUI + Foundation + AVFoundation/Speech all exist on macOS (managers already `#if os(macOS)`-guarded) | **Feasible & mostly shared** — a later phase |
| Windows | Not Swift-native | **Much later / separate effort** |

## Privacy architecture (sensitive mode)
- Conversations go **only** to the user's self-hosted model (their infra).
- Sensitive chats stored **locally + encrypted** (e.g., SQLCipher or
  CryptoKit-sealed records keyed by a Keychain secret), opened behind
  **`LAContext` (Face ID/passcode)**.
- **Capture is opt-in**: default for sensitive mode is *do not* send to RAG /
  meeting store; a per-conversation toggle to include it if the user wants.

## Roadmap (phases)

- **P0 — Scaffold + extract:** new Xcode project (XcodeGen), depend on
  `OpenWebUIKit`; **extract `VoiceKit`** from app #1; minimal voice screen builds.
- **P1 — Companion core (the heart):** PersonaStore + voice-switch + SessionContext
  (declare topic) + **web search always-on in this mode**. Mostly assembles
  existing pieces. *This is the first real vertical slice.*
- **P2 — Session listening + idea capture:** continuous/session mode, transparent
  STT restarts, capture ideas → (server) RAG.
- **P3 — Meeting mode + RAG:** long-form transcription → notes → **ServerRAG**
  first, then **LocalRAG** (`NLContextualEmbedding` + local vectors; save txt+vec).
- **P4 — Private/sensitive mode:** encrypted local store, Face ID, capture opt-in.
- **P5 — Mac app:** shared targets.
- **Later:** live data feeds (sports), Windows.

## Open questions
1. **App name** (replacing the "Companion" placeholder)?
2. **Package strategy:** relative-path now, or extract `OpenWebUIKit`/`VoiceKit`
   to their own repo(s) first?
3. Default **persona(s)** to ship as examples?
4. The **movie "loucura"** the user is saving for later — fold into a phase.
