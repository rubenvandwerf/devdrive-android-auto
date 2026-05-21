# 🚗 DevDrive — Slimme Spraakgestuurde Intercom voor je Auto

> *"Terwijl jij rijdt, bouwt Claude."*

DevDrive transformeert je Renault 5 (of andere Android Auto-compatibele auto) in een **spraakgestuurd command center** voor je lokale ontwikkelomgeving. Gebouwd met **Flutter** en **Node.js**, vormt het een brug tussen je infotainmentsysteem (Android Auto / OpenR Link) en een actieve `claude-code` sessie op je Mac thuis.

Via `node-pty` spawnt de backend een echte pseudo-terminal, streamt output live via WebSockets, en laat jou complexe programmeer­taken uitvoeren, branches aanmaken en pull requests reviewen — puur via je stem en de mediaknoppen op je stuur. Ogen op de weg, handen aan het stuur.

---

## ✨ Functionaliteiten

- **🎙️ Volledig Spraakgestuurd** — Spraak-naar-tekst commando's worden direct doorgestuurd naar je actieve `claude-code` sessie.
- **🕹️ Stuurwiel Integratie** — Kaper de media-intents van Android. Gebruik de fysieke "Volgende" en "Vorige" knoppen op je stuur om Claude's `[Y/n]` prompts te beantwoorden.
- **🔴 Real-Time PTY Bridge** — Een Node.js daemon op je Mac draait een pseudo-terminal (`node-pty`), parseert de output op actie-prompts en stuurt deze via WebSockets naar je auto.
- **🔊 Live TTS Feedback** — Claude's statusupdates en bevestigingsverzoeken worden hardop uitgesproken via de autospeakers.
- **📱 Pre-Drive Dashboard** — Stel vóór je rit de projectmap, Claude-flags en sessie-budget in via een premium web interface.
- **🔒 Veilige Tunnel** — Werkt naadloos met Cloudflare Tunnels. Geen open poorten op je thuisrouter.
- **⚙️ Claude Flags** — Configureer `--auto`, `--dangerously-allow-all` en `--budget` per rit.

---

## 🏗️ Architectuur

```
┌─────────────────────────────────────────────────────────┐
│                    JE AUTO (Android Auto)                │
│  ┌──────────────────────────────────────────────────┐   │
│  │  Flutter App (CarAppService)                     │   │
│  │  ┌──────────┐  ┌──────────┐  ┌────────────────┐ │   │
│  │  │   STT    │  │   TTS    │  │ Stuurwiel Keys │ │   │
│  │  └────┬─────┘  └────▲─────┘  └───────┬────────┘ │   │
│  └───────┼─────────────┼────────────────┼───────────┘   │
└──────────┼─────────────┼────────────────┼───────────────┘
           │  WebSocket  │                │
           ▼  (Cloudflare Tunnel)         │
┌─────────────────────────────────────────────────────────┐
│                   THUIS (Mac Backend)                    │
│  ┌──────────────────────────────────────────────────┐   │
│  │  Node.js Server (backend-pty/)                   │   │
│  │  ┌───────────┐  ┌──────────────┐  ┌───────────┐ │   │
│  │  │  ws       │  │ prompt-      │  │  node-pty │ │   │
│  │  │  server   │  │ detector.js  │  │  manager  │ │   │
│  │  └─────┬─────┘  └──────┬───────┘  └─────┬─────┘ │   │
│  └────────┼───────────────┼────────────────┼────────┘   │
│           └───────────────┴────────────────┘            │
│                           │                             │
│                    ┌──────▼──────┐                      │
│                    │ claude-code │  (in je projectmap)  │
│                    └─────────────┘                      │
└─────────────────────────────────────────────────────────┘
```

Het project is gestructureerd als een **monorepo** met twee hoofdonderdelen:

| Directory | Beschrijving |
|-----------|-------------|
| `/backend-pty` | Node.js daemon op je Mac. Spawnt `claude-code`, onderschept stdout op actie-prompts, en beheert de WebSocket verbinding. |
| `/dashboard` | Premium web Pre-Drive Dashboard. Stel de sessie in vóór je rit (map, flags, budget). |
| `/frontend-flutter` | Flutter app voor je telefoon + Android Auto. Verzorgt STT, TTS, Media Intents en de Android Auto UI templates. |

---

## 🕹️ Stuurwiel Mapping

| Stuurknop | Actie in DevDrive |
|-----------|-------------------|
| ▶️ Play/Pause | Start / Stop spraakherkenning |
| ⏭️ Volgende | Bevestig Claude prompt → `y` (JA) |
| ⏮️ Vorige | Weiger Claude prompt → `n` (NEE / Annuleer) |

---

## 🚀 Aan de Slag

### Vereisten
- Node.js 18+ & npm
- [Flutter SDK](https://flutter.dev/docs/get-started/install) (voor de mobiele app)
- `claude-code` CLI geïnstalleerd en ingelogd (`npm install -g @anthropic-ai/claude-code`)
- Cloudflare account + `cloudflared` (aanbevolen voor tunneling)
- Android Auto-compatibele auto of Android Auto voor Telefoon

### 1. Backend starten

```bash
cd backend-pty
npm install
cp .env.example .env
# Vul je projectmap en poort in in .env
npm run dev
```

**Optioneel:** Stel een Cloudflare Tunnel in om de WebSocket veilig bloot te stellen:

```bash
cloudflared tunnel --url ws://localhost:3001
```

Kopieer de gegenereerde tunnel-URL — die heb je nodig in stap 2.

### 2. Pre-Drive Dashboard openen

Open `dashboard/index.html` in je browser (of serveer via `npx serve dashboard`).

- Selecteer je projectmap
- Stel Claude flags in (`--auto` aanbevolen voor autorijden)
- Stel een sessiebudget in (bijv. $3.00)
- Klik **Sessie Starten**

### 3. Flutter App draaien

```bash
cd frontend-flutter
flutter pub get
# Stel de WebSocket URL in (lokaal of Cloudflare tunnel)
cp lib/config.example.dart lib/config.dart
flutter run
```

> **Tip:** Om de app in je auto te draaien, schakel Developer Mode in bij Android Auto (ga in de app naar Instellingen → Over Android Auto → tik 10x op het versienummer).

---

## ⚙️ Claude Flags Uitleg

| Flag | Beschrijving | Aanbevolen voor rijden? |
|------|-------------|------------------------|
| `--auto` | Claude probeert problemen zelf op te lossen zonder bij elke stap toestemming te vragen | ✅ Ja |
| `--dangerously-allow-all` | Volledige autonomie over file-writes, netwerktoegang etc. | ⚠️ Gebruik bewust |
| `--budget $X.XX` | Maximum kosten per sessie | ✅ Altijd instellen |

---

## 🔧 Workflow Voorbeeld

1. **Tik op Play/Pause** op je stuur — auto luistert
2. **Zeg:** *"Maak een nieuwe branch aan voor de PIN-terminal webhook en zet alvast de Laravel controller en routing op"*
3. **Mac verwerkt** — WebSocket → PTY → claude-code → output streamt terug
4. **Auto meldt:** *"Claude vraagt: Run command: php artisan make:controller TerminalController? Druk Volgende voor Ja, Vorige voor Nee."*
5. **Druk Volgende** op je stuur — Claude voert de opdracht uit
6. **Auto meldt:** *"Controller aangemaakt en branch gepusht."* 🎉

---

## 🛡️ Veiligheid & Privacy

- Alle communicatie verloopt via een versleutelde Cloudflare Tunnel (TLS)
- Je API sleutels verlaten je Mac nooit
- De backend accepteert alleen verbindingen van geauthenticeerde clients (token-gebaseerd)
- `--dangerously-allow-all` vereist expliciet opt-in via het Pre-Drive Dashboard

---

## ⚠️ Disclaimer

Dit is een experimenteel, open-source productiviteitsproject. Gebruik het verantwoord. **Geef altijd prioriteit aan verkeersveiligheid.** Dit project is niet gelieerd aan Anthropic of Renault.

---

## 📄 Licentie

MIT — Zie [LICENSE](LICENSE) voor details.
