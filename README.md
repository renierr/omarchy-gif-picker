# GIF picker for Omarchy

Ein Overlay für die Omarchy-Shell: GIFs suchen (GIPHY, KLIPY oder eigener Ordner) und mit Enter direkt in die aktive App schicken, egal ob Telegram Web, Slack, Discord, WhatsApp Web oder eine andere App.

## Installieren

```bash
omarchy plugin add https://github.com/renierr/omarchy-gif-picker --enable
ln -s ~/.config/omarchy/plugins/cody.gifs/bin/gif-picker ~/.local/bin/gif-picker   # optional, für die CLI
```

Tastenkürzel in `~/.config/hypr/bindings.lua`:

```lua
o.bind("SUPER + CTRL + G", "GIFs", { panel = "cody.gifs" })
hl.layer_rule({ match = { namespace = "^cody-gifs$" }, no_anim = true, animation = "none" })
```

## API-Key (einmalig)

Ohne Key zeigt das Overlay eine Kurzanleitung mit einem Link zur Seite, auf der es den Key gibt: Klick oder **Strg+O** öffnet sie, Rechtsklick oder **Strg+C** kopiert den Link. Danach den Key kopieren, das Overlay wieder öffnen und **Strg+V** drücken. Der Key wird aus der Zwischenablage gelesen und gespeichert.

| Quelle | Key holen | Limit (kostenlos) |
|--------|-----------|-------------------|
| GIPHY  | developers.giphy.com → Create an App → **API** → Key kopieren | ca. 100 Suchen/Stunde (Beta-Key) |
| KLIPY  | partner.klipy.com → API Keys → Key erstellen | 100 Suchen/Stunde (Test-Key) |
| Lokal  | kein Key, `.gif`-Dateien in `~/Pictures/GIFs` legen | – |

Per Terminal geht es auch: `gif-picker key giphy <KEY>` bzw. `gif-picker key klipy <KEY>`.
Die Keys liegen in `~/.config/gif-picker/config.json` (Rechte 600).

## Bedienung

| Taste | Aktion |
|-------|--------|
| Tippen | suchen (leer = Trends der Quelle) |
| Pfeiltasten, Maus | auswählen; ↑ aus der ersten Reihe springt in „Zuletzt verwendet“ |
| Enter / Klick | GIF senden (wie eingestellt: Link oder Datei) |
| Shift+Enter / Shift+Klick | GIF auf die andere Art senden (Link ↔ Datei) |
| Tab / Shift+Tab | Quelle wechseln: GIPHY → KLIPY → Lokal |
| Strg+L | senden als **Link** oder **Datei** |
| Strg+D / Rechtsklick | als Favorit merken oder wieder entfernen (★) |
| Strg+T / Tabs im Kopf | zwischen **GIFs** und **Stickern** wechseln |
| Strg+E | nach dem Einfügen automatisch abschicken (an/aus) |
| Strg+, oder Zahnrad | Einstellungen |
| Esc | Suche leeren / schließen |

**Ohne Suchbegriff** zeigt das Overlay die Trends der Quelle (GIPHY `trending`, KLIPY `gifs/trending`, je 48 Stück, gefiltert nach Jugendschutz) bzw. beim lokalen Ordner die neuesten Dateien. Darüber stehen deine **Favoriten** (bis 200, `~/.local/state/gif-picker/favorites.json`) und die **zuletzt gesendeten** GIFs (bis 24, `recent.json`). Mit ↑ aus der ersten Reihe springst du hinein.

**Sticker** (GIPHY `stickers/…`, KLIPY `stickers/…`) haben einen transparenten Hintergrund und werden deshalb nicht zugeschnitten. Für den eigenen Ordner gibt es keine Sticker.

**Link** fügt die GIF-URL ein. Telegram, Slack und Discord zeigen sie als animiertes GIF an.
**Datei** lädt das GIF herunter (Cache: `~/.cache/gif-picker`, 7 Tage) und legt es als Datei in die Zwischenablage (`text/uri-list`). Die App bekommt es dann wie ein angehängtes GIF.
Eigene GIFs aus dem lokalen Ordner gehen immer als Datei raus.

## Einstellungen

Zahnrad oder **Strg+,**. Mit ↑↓ wählst du eine Zeile, mit ←→ änderst du sie, Enter übernimmt, Esc geht zurück. Mit der Maus klickst du einfach die Optionen an.

- **Quelle:** GIPHY, KLIPY, Lokal
- **Inhalt:** GIFs oder Sticker
- **Senden als:** Link oder Datei
- **Sofort abschicken:** Enter nach dem Einfügen
- **Jugendschutz:** G, PG, PG-13, R (bei KLIPY: `content_filter` high, medium, low, off)
- **Zuletzt verwendet:** Verlauf zeigen und merken
- **Sticker als WebP:** Sticker im Datei-Modus als WebP statt als GIF senden. In **Telegram Desktop** wird daraus ein echter, transparenter Sticker, aber nur, wenn im Einfüge-Dialog „Send as a document“ angehakt ist (die Einstellung merkt sich Telegram), und **ohne Animation**: Telegram zeigt WebP-Sticker immer als Standbild, animierte Sticker gibt es dort nur als TGS oder WebM aus Sticker-Packs. **Telegram Web** verschickt WebP immer als Datei. Ist die Option aus, geht der Sticker als animiertes GIF raus.
- **API-Keys:** einfügen aus der Zwischenablage, Key holen ↗, entfernen
- **Eigener GIF-Ordner:** öffnen; ändern mit `gif-picker set localDir <pfad>`
- **Favoriten:** leeren
- **Verlauf:** leeren

## Entwickeln

```bash
tests/run.sh                                   # Backend gegen Fixtures (kein Netz) + Model-Tests
omarchy plugin validate .
ln -sfn "$PWD" ~/.config/omarchy/plugins/cody.gifs
```

Liegt das Plugin als Symlink ein, lädt die Shell QML-Änderungen nicht immer neu. Dann hilft `omarchy restart shell`.

KLIPYs Antwortformat ist nicht vollständig dokumentiert. Der Parser liest `data.data[].file.{sm,md,hd}.gif.url` (mit echtem Key geprüft) und akzeptiert ein paar Varianten davon.
