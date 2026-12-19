.pragma library

// Pure helpers for Gifs.qml, kept QML-free so tests/model.test.mjs can run them.

var PROVIDERS = ["giphy", "klipy", "local"]
var MAX_ITEMS = 200
var MODES = ["link", "file"]
var KINDS = ["gifs", "stickers"]
var RATINGS = ["g", "pg", "pg-13", "r"]

// Rows of the settings page, in display order. `kind` decides how a row
// reacts to Left/Right/Enter; `options` lists the values a choice cycles.
var SETTINGS = [
  { key: "provider", kind: "choice", options: PROVIDERS },
  { key: "kind", kind: "choice", options: KINDS },
  { key: "mode", kind: "choice", options: MODES },
  { key: "enter", kind: "toggle" },
  { key: "rating", kind: "choice", options: RATINGS },
  { key: "showRecent", kind: "toggle" },
  { key: "stickerWebp", kind: "toggle" },
  { key: "giphyKey", kind: "key", provider: "giphy" },
  { key: "klipyKey", kind: "key", provider: "klipy" },
  { key: "localDir", kind: "folder" },
  { key: "clearFavorites", kind: "action" },
  { key: "clearRecent", kind: "action" }
]

// url -> true, for marking favorited tiles.
function urlSet(items) {
  var set = {}
  for (var i = 0; i < (items || []).length; i++) set[items[i].url] = true
  return set
}

// The value a choice row moves to, wrapping around.
function cycle(options, current, delta) {
  var i = options.indexOf(current)
  if (i < 0) i = 0
  return options[(i + delta + options.length) % options.length]
}

function nextProvider(current, delta) {
  var i = PROVIDERS.indexOf(current)
  if (i < 0) i = 0
  return PROVIDERS[(i + (delta || 1) + PROVIDERS.length) % PROVIDERS.length]
}

// The first source that can search right now, preferring the current one.
function firstReady(status) {
  if (!status || !status.ready) return ""
  if (status.ready[status.provider]) return status.provider
  for (var i = 0; i < PROVIDERS.length; i++) if (status.ready[PROVIDERS[i]]) return PROVIDERS[i]
  return ""
}

function providerLabel(p) {
  return p === "giphy" ? "GIPHY" : p === "klipy" ? "KLIPY" : "Local"
}

function safeUrl(u, allowFile) {
  if (typeof u !== "string" || u.length > 2000) return ""
  if (/[\s"<>]/.test(u)) return ""
  if (u.indexOf("https://") === 0) return u
  if (allowFile && u.indexOf("file:///") === 0) return u
  return ""
}

// Parses the backend's search output. Anything malformed becomes an empty,
// errored result instead of reaching the view.
function parseResults(raw) {
  var out = { query: "", provider: "", kind: "gifs", error: "", items: [] }
  var data
  try { data = JSON.parse(raw) } catch (e) { out.error = "request-failed"; return out }
  if (!data || typeof data !== "object") { out.error = "request-failed"; return out }
  out.query = typeof data.query === "string" ? data.query.slice(0, 100) : ""
  out.provider = PROVIDERS.indexOf(data.provider) >= 0 ? data.provider : ""
  out.kind = data.kind === "stickers" ? "stickers" : "gifs"
  out.error = typeof data.error === "string" ? data.error.slice(0, 40) : ""
  var items = Array.isArray(data.items) ? data.items : []
  var isLocal = out.provider === "local"
  for (var i = 0; i < items.length && out.items.length < MAX_ITEMS; i++) {
    var it = items[i]
    if (!it || typeof it !== "object") continue
    var preview = safeUrl(it.preview, isLocal)
    var url = typeof it.url === "string" ? it.url : ""
    url = isLocal ? (url.charAt(0) === "/" && url.length < 2000 ? url : "") : safeUrl(url, false)
    if (!preview || !url) continue
    out.items.push({
      id: String(it.id || "").slice(0, 2000),
      title: typeof it.title === "string" ? it.title.slice(0, 120) : "",
      preview: preview,
      url: url,
      webp: safeUrl(it.webp, false)
    })
  }
  return out
}

function parseRecent(list) {
  var out = []
  if (!Array.isArray(list)) return out
  for (var i = 0; i < list.length && out.length < 50; i++) {
    var it = list[i]
    if (!it || typeof it !== "object" || PROVIDERS.indexOf(it.provider) < 0) continue
    var isLocal = it.provider === "local"
    var preview = safeUrl(it.preview, isLocal)
    var url = typeof it.url === "string" ? it.url : ""
    url = isLocal ? (url.charAt(0) === "/" && url.length < 2000 ? url : "") : safeUrl(url, false)
    if (!preview || !url) continue
    out.push({ id: url, provider: it.provider, preview: preview, url: url, webp: safeUrl(it.webp, false),
               title: typeof it.title === "string" ? it.title.slice(0, 120) : "" })
  }
  return out
}

function parseStatus(raw) {
  var s = { provider: "giphy", mode: "link", enter: true, rating: "pg-13", locale: "en", showRecent: true, stickerWebp: false, localDir: "",
            kind: "gifs", keys: { giphy: false, klipy: false }, ready: { giphy: false, klipy: false, local: false },
            recent: [], favorites: [] }
  var data
  try { data = JSON.parse(raw) } catch (e) { return s }
  if (!data || typeof data !== "object") return s
  if (PROVIDERS.indexOf(data.provider) >= 0) s.provider = data.provider
  if (data.mode === "file" || data.mode === "link") s.mode = data.mode
  s.enter = data.enter !== false
  s.showRecent = data.showRecent !== false
  s.stickerWebp = data.stickerWebp === true
  if (RATINGS.indexOf(data.rating) >= 0) s.rating = data.rating
  if (typeof data.locale === "string" && /^[a-z]{2}$/.test(data.locale)) s.locale = data.locale
  if (data.keys && typeof data.keys === "object") { s.keys.giphy = data.keys.giphy === true; s.keys.klipy = data.keys.klipy === true }
  s.recent = parseRecent(data.recent)
  s.favorites = parseRecent(data.favorites)
  s.kind = data.kind === "stickers" ? "stickers" : "gifs"
  if (typeof data.localDir === "string") s.localDir = data.localDir.slice(0, 500)
  if (data.ready && typeof data.ready === "object")
    for (var i = 0; i < PROVIDERS.length; i++) s.ready[PROVIDERS[i]] = data.ready[PROVIDERS[i]] === true
  return s
}

if (typeof module !== "undefined") module.exports = { SETTINGS: SETTINGS, urlSet: urlSet, cycle: cycle, parseRecent: parseRecent, nextProvider: nextProvider, firstReady: firstReady, providerLabel: providerLabel, safeUrl: safeUrl, parseResults: parseResults, parseStatus: parseStatus }
