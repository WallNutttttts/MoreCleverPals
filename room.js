// GitHub is only a transport. A room is online only after local authentication.
const TTL = 7380
const POLL = 90_000
const HOUR = 3_600_000
const decoder = new TextDecoder("utf-8", { fatal: true })

export function validRepo(name) {
  if (typeof name !== "string" || name.length > 140) return false
  const parts = name.split("/")
  if (parts.length !== 2) return false
  const [owner, repo] = parts
  return /^[a-zA-Z0-9-]{1,39}$/.test(owner) && !/(^-|-$|--)/.test(owner)
    && /^[a-zA-Z0-9._-]{1,100}$/.test(repo) && !/^\.+$/.test(repo)
}

function requireValue(ok) {
  if (!ok) throw new Error("format")
}

function bytes(text, max) {
  requireValue(typeof text === "string" && text.length > 0 && text.length <= max
    && text.length % 4 === 0 && /^[A-Za-z0-9+/]+={0,2}$/.test(text))
  const raw = atob(text)
  requireValue(btoa(raw) === text)
  return Uint8Array.from(raw, c => c.charCodeAt(0))
}

function samePacket(a, b) {
  return b && ["salt", "iv", "ciphertext"].every(field =>
    a[field].length === b[field].length && a[field].every((byte, i) => byte === b[field][i]))
}

export function parsePacket(response) {
  requireValue(response?.type === "file" && response.encoding === "base64"
    && typeof response.content === "string" && response.content.length <= 16_384)
  const file = bytes(response.content.replace(/[\r\n]/g, ""), 16_384)
  const obj = JSON.parse(decoder.decode(file))
  requireValue(obj?.v === 1)
  if (obj.offline === true && Object.keys(obj).length === 2) return null
  requireValue(Object.keys(obj).length === 4)
  const salt = bytes(obj.salt, 24)
  const iv = bytes(obj.iv, 16)
  const ciphertext = bytes(obj.ciphertext, 8192)
  requireValue(salt.length === 16 && iv.length === 12 && ciphertext.length > 16)
  return { salt, iv, ciphertext }
}

export function checkPayload(data, now) {
  const { code, updated, expires } = data ?? {}
  requireValue(typeof code === "string" && /^[A-Za-z0-9-]{4,32}$/.test(code)
    && Number.isSafeInteger(updated) && Number.isSafeInteger(expires)
    && updated >= 0 && expires > updated && expires - updated <= TTL)
  if (updated * 1000 > now) throw new Error("clock")
  if (expires * 1000 <= now) throw new Error("expired")
  return { code, updated, expires }
}

export async function importPassword(value) {
  if (!globalThis.crypto?.subtle) throw new Error("unsupported")
  if (typeof value !== "string" || !value.length) throw new Error("auth")
  const raw = new TextEncoder().encode(value)
  try {
    return await crypto.subtle.importKey("raw", raw, "PBKDF2", false, ["deriveKey"])
  } finally {
    raw.fill(0)
  }
}

export async function decrypt(packet, passwordKey) {
  const key = await crypto.subtle.deriveKey({
    name: "PBKDF2", salt: packet.salt, iterations: 600000, hash: "SHA-256"
  }, passwordKey, { name: "AES-GCM", length: 256 }, false, ["decrypt"])
  let plaintext
  try {
    plaintext = new Uint8Array(await crypto.subtle.decrypt({
      name: "AES-GCM", iv: packet.iv, tagLength: 128
    }, key, packet.ciphertext))
  } catch {
    throw new Error("auth")
  }
  try {
    return JSON.parse(decoder.decode(plaintext))
  } finally {
    plaintext.fill(0)
  }
}

function waitForLimit(response, now) {
  const seconds = Number(response.headers?.get("retry-after"))
  const reset = Number(response.headers?.get("x-ratelimit-reset")) * 1000
  return Math.min(HOUR, Math.max(POLL, reset - now || 0, seconds * 1000 || 0))
}

export async function readRoom(repo, signal, fetcher = fetch) {
  if (!validRepo(repo)) throw new Error("invalid")
  const url = "https://api.github.com/repos/" + repo + "/contents/mcp-room.json"
  const response = await fetcher(url, {
    method: "GET", cache: "no-store", credentials: "omit", referrerPolicy: "no-referrer",
    redirect: "error", signal, headers: { Accept: "application/vnd.github+json" }
  })
  if (response.status === 403 || response.status === 429) {
    const error = new Error("limited")
    error.wait = waitForLimit(response, Date.now())
    throw error
  }
  if (response.status === 404) throw new Error("missing")
  if (!response.ok) throw new Error("network")
  try {
    return parsePacket(await response.json())
  } catch {
    throw new Error(signal?.aborted ? "network" : "format")
  }
}

// No persistent state. Every route change, lock or timeout invalidates pending work,
// including Web Crypto operations which cannot be interrupted by an AbortSignal.
export class Room {
  #packet = null
  #expiredPacket = null
  #key = null
  #plain = null
  #gen = 0
  #controller = null
  #calls = []
  #blocked = 0
  #next = 0
  #lastTick = 0
  repo = ""
  status = "welcome"
  visible = true
  connected = true

  constructor(change, read = readRoom, clock = Date.now) {
    this.change = change
    this.read = read
    this.now = clock
  }

  #drop(clearPacket = true) {
    this.#gen++
    this.#controller?.abort()
    this.#controller = this.#key = this.#plain = null
    if (clearPacket) this.#packet = null
  }

  #set(status) {
    this.status = status
    this.change()
  }

  select(repo) {
    this.#drop()
    this.#expiredPacket = null
    this.repo = validRepo(repo) ? repo : ""
    this.#next = 0
    this.#set(!repo ? "welcome" : !this.repo ? "invalid" : this.connected ? "loading" : "network")
    return this.tick()
  }

  lock() {
    const refreshing = this.#controller !== null || this.status === "loading"
    this.#drop(refreshing)
    if (refreshing) this.#next = 0
    this.#set(this.#packet ? "locked" : this.repo ? "loading" : "welcome")
  }

  connection(online) {
    this.connected = online
    if (!this.repo) return
    if (!online) {
      this.#drop()
      this.#set("network")
    } else {
      this.#next = 0
      return this.tick()
    }
  }

  visibility(show) {
    // Never flash a cached code while checking a room after a long absence.
    if (show && !this.visible && this.#plain && (this.#controller || this.now() >= this.#next)) {
      this.status = "loading"
    }
    this.visible = show
    const update = this.tick()
    this.change()
    return update
  }

  // Check time again at every read, including a copy click after a sleeping tab.
  get invite() {
    if (!this.visible || !this.connected || this.status !== "online" || !this.#plain) return null
    const now = this.now()
    return now >= this.#lastTick && this.#plain.updated * 1000 <= now && this.#plain.expires * 1000 > now
      ? this.#plain : null
  }

  get canLock() {
    return this.visible && (this.#key !== null || this.status === "unlocking")
  }

  get busy() {
    return this.#controller !== null || this.status === "unlocking"
  }

  #earliest(manual) {
    const now = this.now()
    this.#calls = this.#calls.filter(t => now - t < HOUR)
    const quota = this.#calls.length >= 50 ? this.#calls[0] + HOUR : 0
    const gap = this.#calls.length ? this.#calls.at(-1) + (manual ? 12_000 : 2500) : 0
    return Math.max(this.#blocked, gap, quota, manual ? 0 : this.#next)
  }

  wait(manual = false) {
    return Math.max(0, Math.ceil((this.#earliest(manual) - this.now()) / 1000))
  }

  async #open(keyPromise) {
    const token = ++this.#gen
    this.#plain = this.#key = null
    this.#set("unlocking")
    try {
      const key = await keyPromise
      if (token !== this.#gen) return
      const data = await decrypt(this.#packet, key)
      if (token !== this.#gen) return
      this.#plain = checkPayload(data, this.now())
      this.#key = key
      this.#set("online")
    } catch (error) {
      if (token !== this.#gen) return
      const reason = ["expired", "clock", "auth", "unsupported"].includes(error.message)
        ? error.message : "format"
      if (reason === "expired") this.#expiredPacket = this.#packet
      this.#drop(reason !== "auth")
      this.#set(reason)
    }
  }

  unlock(password) {
    if (!this.#packet || this.busy || !this.visible || !this.connected) return
    return this.#open(importPassword(password))
  }

  async tick(manual = false) {
    const now = this.now()
    if (this.#plain && (now < this.#lastTick || now >= this.#plain.expires * 1000)) {
      if (now >= this.#plain.expires * 1000) this.#expiredPacket = this.#packet
      this.#drop()
      this.#set(now < this.#lastTick ? "clock" : "expired")
    }
    this.#lastTick = now
    if (!this.repo || !this.visible || !this.connected || this.busy || this.wait(manual)) return

    const token = ++this.#gen
    const controller = new AbortController()
    this.#controller = controller
    const timeout = setTimeout(() => controller.abort(), 15_000)
    this.#calls.push(now)
    this.#next = now + POLL
    if (!this.#plain) this.#set("loading")
    try {
      const packet = await this.read(this.repo, controller.signal)
      if (token !== this.#gen) return
      if (controller.signal.aborted) throw new Error("network")
      this.#controller = null
      if (!packet) {
        this.#drop()
        this.#set("offline")
        return
      }
      // The publisher may leave an expired file in place. Remember only the
      // ciphertext for this room, so it won't prompt for the same passphrase.
      if (samePacket(packet, this.#expiredPacket)) return this.#set("expired")
      this.#expiredPacket = null
      this.#packet = packet
      if (this.#key) return this.#open(this.#key)
      this.#set("locked")
    } catch (error) {
      if (token !== this.#gen) return
      this.#drop()
      if (error.wait) this.#blocked = this.now() + error.wait
      this.#set(["missing", "limited", "format"].includes(error.message) ? error.message : "network")
    } finally {
      clearTimeout(timeout)
    }
  }
}
