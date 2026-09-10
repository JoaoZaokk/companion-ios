# Companion

Companheiro de conversa **por voz**, nativo (iPhone/iPad + macOS), cliente de um
servidor Open WebUI. `DESIGN.md` é o norte do produto.

## Build

```bash
./setup.sh                 # instala XcodeGen, pede o Team ID, gera o .xcodeproj
open Companion.xcodeproj   # ⌘R (esquema Companion = iOS, Companion-Mac = macOS)
```

Regenerar o projeto depois de mexer no `project.yml`:

```bash
xcodegen generate
```

## Modelo Whisper embutido (não vive no git)

O target iOS embute o Whisper Base multilíngue + o encoder CoreML (Neural
Engine), para que a transcrição on-device funcione sem download nenhum. Os
arquivos ficam em `App/BundledModels/` e são **gitignored** (147 MB). O target
macOS **não** os embute, de propósito (mantém o app do Mac pequeno).

Num clone novo — ou depois de uma limpeza de disco — restaure com:

```bash
./Scripts/restore-models.sh
```

O build **funciona sem eles**: a cópia é feita por um script de build que emite
um `warning:` quando o modelo falta. Sem os arquivos o app compila e roda; só
não transcreve on-device.

> ⚠️ **`optional: true` do XcodeGen não dá essa garantia.** Era o que este
> projeto usava, e ele apenas tolera o arquivo ausente na *geração* do
> `.xcodeproj` — a build phase de resources continua exigindo o arquivo e o
> build falha com *"The file … couldn't be opened because there is no such
> file"*. Regenerar o projeto não resolve. Foi assim que uma limpeza de disco em
> agosto/2026 travou este repo **e** o Redoma-iOS ao mesmo tempo. Por isso a
> cópia virou `postCompileScripts` no `project.yml`, com
> `ENABLE_USER_SCRIPT_SANDBOXING: NO` no target iOS (o script escreve dentro do
> bundle do app).

Verificado nos dois estados: com o modelo presente ele vai parar dentro do
`Companion.app`; sem o modelo o build passa e imprime o aviso.
