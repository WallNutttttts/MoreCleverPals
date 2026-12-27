// A tiny offline DOM harness for the page's event wiring. No browser or network is used.
import { test } from "node:test"
import assert from "node:assert/strict"
import { readFile } from "node:fs/promises"
import { createCipheriv, pbkdf2Sync, randomBytes } from "node:crypto"
import { setTimeout as pause } from "node:timers/promises"

const file = name => readFile(new URL("../web/" + name, import.meta.url), "utf8")
const html = await file("index.html")

test("static page ships local assets and no persistence or tracking hooks", async () => {
  const source = (await file("app.js")) + (await file("room.js"))
  assert.doesNotMatch(source, /\b(localStorage|sessionStorage|indexedDB|sendBeacon|innerHTML|document\.cookie|console\.)/)
  assert.doesNotMatch(html, /(?:src|action)="https?:|<input[^>]+ name=/)
  assert.match(html, /connect-src https:\/\/api.github.com;/)
  assert.match(html, /form-action 'none'/)
  assert.match(html, /https:\/\/github.com\/WallNutttttts\/MoreCleverPals#readme/)
  assert.match(await file("style.css"), /@media \(max-width: 740px\)/)
  const image = await readFile(new URL("../web/mascot.png", import.meta.url))
  assert.equal(image.subarray(1, 4).toString(), "PNG")
})

function target() {
  const listeners = new Map()
  return {
    dataset: {}, value: "", textContent: "", attributes: {}, hidden: false,
    focus() {},
    setAttribute(key, value) { this.attributes[key] = value },
    addEventListener(type, fn) { listeners.set(type, fn) },
    trigger(type, fields = {}) {
      assert.ok(listeners.has(type), type)
      return listeners.get(type)({ preventDefault() {}, ...fields })
    }
  }
}

function fixture() {
  const salt = randomBytes(16), iv = randomBytes(12)
  const key = pbkdf2Sync("001234", salt, 600000, 32, "sha256")
  const cipher = createCipheriv("aes-256-gcm", key, iv)
  const updated = Math.floor(Date.now() / 1000)
  const body = JSON.stringify({ code: "DEMO-ONLY", updated, expires: updated + 1800 })
  const ciphertext = Buffer.concat([cipher.update(body), cipher.final(), cipher.getAuthTag()])
  const envelope = JSON.stringify({
    v: 1, salt: salt.toString("base64"), iv: iv.toString("base64"), ciphertext: ciphertext.toString("base64")
  })
  return { type: "file", encoding: "base64", content: Buffer.from(envelope).toString("base64") }
}

test("visitor flow validates the route, switches language, unlocks, copies and clears", async t => {
  const all = new Map()
  const translated = []
  for (const [tag] of html.matchAll(/<[a-z][^>]*>/gi)) {
    const id = tag.match(/\bid="([^"]+)"/)?.[1]
    const key = tag.match(/\bdata-t="([^"]+)"/)?.[1]
    const element = target()
    if (id) {
      assert.ok(!all.has(id), "unique id " + id)
      all.set(id, element)
    }
    if (key) {
      element.dataset.t = key
      translated.push(element)
    }
  }
  const $ = id => {
    assert.ok(all.has(id), "missing element " + id)
    return all.get(id)
  }
  const page = { ...target(), documentElement: {}, getElementById: $, querySelectorAll: () => translated }
  const browser = target()
  const url = { hash: "" }
  const copies = []
  const requests = []
  const data = fixture()
  const globals = {
    document: page, window: browser, location: url, setInterval() {},
    navigator: { language: "zh-CN", onLine: true, clipboard: { writeText: async value => copies.push(value) } },
    fetch: async address => {
      requests.push(address)
      return { ok: true, json: async () => data }
    }
  }
  t.after(() => browser.trigger("pagehide"))
  for (const [name, value] of Object.entries(globals)) {
    const original = Object.getOwnPropertyDescriptor(globalThis, name)
    Object.defineProperty(globalThis, name, { configurable: true, value })
    t.after(() => {
      if (original) Object.defineProperty(globalThis, name, original)
      else delete globalThis[name]
    })
  }
  await import("../web/app.js")
  assert.equal(page.documentElement.lang, "zh-Hans")
  assert.ok(translated.every(e => e.textContent))
  assert.equal($("choose").hidden, false)
  $("repo").value = "../other"
  $("choose").trigger("submit")
  assert.equal($("invalid").hidden, false)
  assert.equal(requests.length, 0)
  $("en").trigger("click")
  assert.equal(page.documentElement.lang, "en")
  assert.ok(translated.every(e => e.textContent))
  url.hash = "#demo/room"
  browser.trigger("hashchange")
  await pause(0)
  assert.equal($("unlock").hidden, false)
  assert.equal($("address").textContent, "demo/room")
  assert.match($("hint").textContent, /six-digit/)
  $("zh").trigger("click")
  assert.match($("hint").textContent, /6 位数字口令/)
  $("en").trigger("click")
  $("password").value = "001234"
  $("unlock").trigger("submit")
  assert.equal($("password").value, "")
  for (let i = 0; $("result").hidden && i < 300; i++) await pause(10)
  assert.equal($("code").textContent, "DEMO-ONLY")
  assert.ok($("expiry").dateTime.endsWith("Z"))
  await $("copy").trigger("click")
  page.hidden = true
  page.trigger("visibilitychange")
  assert.equal($("result").hidden, true)
  assert.equal($("code").textContent, "")
  assert.equal($("expiry").dateTime, "")
  await $("copy").trigger("click")
  assert.deepEqual(copies, ["DEMO-ONLY"])
  page.hidden = false
  page.trigger("visibilitychange")
  assert.equal($("code").textContent, "DEMO-ONLY")
  $("hide").trigger("click")
  assert.equal($("code").textContent, "")
  assert.equal($("unlock").hidden, false)
  $("password").value = "other test"
  $("change").trigger("click")
  assert.equal($("password").value, "")
  assert.equal($("room").hidden, true)
  page.hidden = true
  page.trigger("visibilitychange")
  browser.trigger("pagehide")
  url.hash = "#demo/other"
  page.hidden = false
  globals.navigator.onLine = false
  browser.trigger("pageshow", { persisted: true })
  assert.equal($("address").textContent, "demo/other")
  assert.equal($("status").textContent, "Connection unavailable")
  assert.equal($("code").textContent, "")
  assert.deepEqual(requests, ["https://api.github.com/repos/demo/room/contents/mcp-room.json"])
})
