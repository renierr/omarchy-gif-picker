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
| Tippen | suchen (leer = Trending) |
| Pfeiltasten, Maus | auswählen |
| Enter / Klick | GIF senden |
| Tab / Shift+Tab | Quelle wechseln: GIPHY → KLIPY → Lokal |
| Strg+L | senden als **Link** oder **Datei** |
| Strg+E | Enter nach dem Einfügen automatisch drücken (an/aus) |
| Esc | Suche leeren / schließen |

**Link** fügt die GIF-URL ein. Telegram, Slack und Discord zeigen sie als animiertes GIF an.
**Datei** lädt das GIF herunter (Cache: `~/.cache/gif-picker`, 7 Tage) und legt es als Datei in die Zwischenablage (`text/uri-list`). Die App bekommt es dann wie ein angehängtes GIF.
Eigene GIFs aus dem lokalen Ordner gehen immer als Datei raus.

Weitere Einstellungen: `gif-picker set rating g|pg|pg-13|r`, `gif-picker set locale de`, `gif-picker set localDir <pfad>`.

## Entwickeln

```bash
tests/run.sh                                   # Backend gegen Fixtures (kein Netz) + Model-Tests
omarchy plugin validate .
ln -sfn "$PWD" ~/.config/omarchy/plugins/cody.gifs
```

Liegt das Plugin als Symlink ein, lädt die Shell QML-Änderungen nicht immer neu. Dann hilft `omarchy restart shell`.

Hinweis: KLIPYs Antwortformat ist nicht vollständig dokumentiert. Der Parser akzeptiert `data.data[].file.{sm,md,hd}.gif.url` und ein paar Varianten davon. Mit einem echten Key gegenprüfen.
