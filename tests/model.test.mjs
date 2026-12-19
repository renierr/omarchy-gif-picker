import { readFileSync } from "node:fs"
import vm from "node:vm"
import assert from "node:assert/strict"

const src = readFileSync(new URL("../GifModel.js", import.meta.url), "utf8").replace(".pragma library", "")
const ctx = { module: { exports: {} } }
vm.runInNewContext(src, ctx)
const M = ctx.module.exports

const r = M.parseResults(JSON.stringify({ query: "x", provider: "giphy", error: "", items: [
  { id: "1", title: "<img src='https://evil.invalid'>", preview: "https://a/1.gif", url: "https://a/1.gif" },
  { id: "2", preview: "file:///etc/passwd", url: "https://a/2.gif" },
  { id: "3", preview: "https://a/3.gif", url: "javascript:alert(1)" },
  { id: "4", preview: "https://a/4 .gif", url: "https://a/4.gif" },
] }))
assert.equal(JSON.stringify(r.items.map(i => i.id)), JSON.stringify(["1"]), "only safe https items for remote providers")

const local = M.parseResults(JSON.stringify({ query: "", provider: "local", items: [
  { id: "a", preview: "file:///home/u/a.gif", url: "/home/u/a.gif" },
  { id: "b", preview: "file:///home/u/b.gif", url: "relative/b.gif" },
] }))
assert.equal(JSON.stringify(local.items.map(i => i.id)), JSON.stringify(["a"]), "local needs absolute paths")

assert.equal(M.parseResults("garbage").error, "request-failed")
assert.equal(M.parseResults(JSON.stringify({ provider: "evil" })).provider, "")
assert.equal(M.nextProvider("giphy", 1), "klipy")
assert.equal(M.nextProvider("giphy", -1), "local")
assert.equal(M.parseStatus("nope").provider, "giphy")
assert.equal(M.parseStatus(JSON.stringify({ ready: { giphy: "yes" } })).ready.giphy, false)
console.log("ok   model tests")

const st = (provider, ready) => ({ provider, ready })
assert.equal(M.firstReady(st("klipy", { giphy: false, klipy: false, local: true })), "local")
assert.equal(M.firstReady(st("klipy", { giphy: true, klipy: true, local: true })), "klipy")
assert.equal(M.firstReady(st("klipy", { giphy: false, klipy: false, local: false })), "")
console.log("ok   firstReady")

assert.equal(M.cycle(["a","b","c"], "c", 1), "a")
assert.equal(M.cycle(["a","b","c"], "a", -1), "c")
const rs = M.parseStatus(JSON.stringify({ showRecent: false, rating: "x", recent: [
  { provider: "klipy", url: "https://a/1.gif", preview: "https://a/1s.gif", title: "<b>x</b>" },
  { provider: "klipy", url: "https://a/2.gif", preview: "file:///etc/passwd" },
  { provider: "local", url: "/home/u/a.gif", preview: "file:///home/u/a.gif" },
  { provider: "evil", url: "https://a/3.gif", preview: "https://a/3.gif" },
] }))
assert.equal(rs.showRecent, false)
assert.equal(rs.rating, "pg-13")
assert.equal(JSON.stringify(rs.recent.map(r => r.url)), JSON.stringify(["https://a/1.gif", "/home/u/a.gif"]))
console.log("ok   settings + recent model")

const fs = M.parseStatus(JSON.stringify({ kind: "stickers", favorites: [
  { provider: "giphy", url: "https://a/f.gif", preview: "https://a/fs.gif", title: "F" },
  { provider: "giphy", url: "https://a/g.gif", preview: "data:x" } ] }))
assert.equal(fs.kind, "stickers")
assert.equal(fs.favorites.length, 1)
assert.equal(M.parseStatus(JSON.stringify({ kind: "memes" })).kind, "gifs")
assert.equal(M.urlSet(fs.favorites)["https://a/f.gif"], true)
assert.equal(M.parseResults(JSON.stringify({ provider: "klipy", kind: "stickers", items: [] })).kind, "stickers")
console.log("ok   favorites + kind model")

const wr = M.parseResults(JSON.stringify({ provider: "klipy", kind: "stickers", items: [
  { id: "1", preview: "https://a/1.gif", url: "https://a/1.gif", webp: "https://a/1.webp" },
  { id: "2", preview: "https://a/2.gif", url: "https://a/2.gif", webp: "javascript:x" } ] }))
assert.equal(wr.items[0].webp, "https://a/1.webp")
assert.equal(wr.items[1].webp, "")
assert.equal(M.parseStatus(JSON.stringify({ stickerWebp: true })).stickerWebp, true)
console.log("ok   webp model")
