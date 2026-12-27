import { test } from "node:test"
import assert from "node:assert/strict"
import { createCipheriv, pbkdf2Sync, randomBytes } from "node:crypto"
import { checkPayload, decrypt, importPassword, parsePacket, readRoom, Room, validRepo } from "../web/room.js"

// Independent producer for synthetic fixtures. Nothing is fetched or persisted.
const now = 1800000000
const original = { code: "TEST-demo-09", updated: now, expires: now + 181 }
const pass = "  海风 e\u0301🌲  "
const base64 = data => Buffer.from(data).toString("base64")
const api = data => ({
  type: "file", encoding: "base64", content: base64(JSON.stringify(data)).replace(/.{48}/g, "$&\n")
})
function encrypt(data, password) {
  const salt = randomBytes(16)
  const iv = randomBytes(12)
  const key = pbkdf2Sync(password, salt, 600000, 32, "sha256")
  const cipher = createCipheriv("aes-256-gcm", key, iv)
  const encrypted = Buffer.concat([cipher.update(JSON.stringify(data), "utf8"), cipher.final(), cipher.getAuthTag()])
  return { v: 1, salt: base64(salt), iv: base64(iv), ciphertext: base64(encrypted) }
}
const wrapped = encrypt(original, pass)
const packet = parsePacket(api(wrapped))

test("repository validation rejects traversal, encoding tricks and untrusted URLs before fetching", async () => {
  for (const repo of ["WallNutttttts/MoreCleverPals", "a/User._-3", "Z-2/.github", "t/r"]) {
    assert.equal(validRepo(repo), true)
  }
  for (const repo of [null, "", "a", "a/", "/b", "-a/b", "a-/b", "a--b/c", "a/.", "a/..", "a/...",
    "a/b/../x", "a/b?ref=foo", "a/b#foo", "a\\b/c", "a/b\n", "a/%2e", "a/b%2fc", "a/b@c",
    "a/💛", "https://github.com/a/b", "a".repeat(40) + "/b", "a/" + "b".repeat(101)]) {
    assert.equal(validRepo(repo), false, String(repo))
    await assert.rejects(readRoom(repo, null, () => assert.fail("unexpected request")), /invalid/)
  }
})

test("anonymous Contents request has a single fixed origin, default branch and no redirects", async () => {
  const signal = new AbortController().signal
  let calls = 0
  const result = await readRoom("Friend/room", signal, async (url, options) => {
    calls++
    assert.equal(url, "https://api.github.com/repos/Friend/room/contents/mcp-room.json")
    assert.deepEqual(options, {
      method: "GET", cache: "no-store", credentials: "omit", referrerPolicy: "no-referrer",
      redirect: "error", signal, headers: { Accept: "application/vnd.github+json" }
    })
    return { ok: true, json: async () => api(wrapped) }
  })
  assert.equal(calls, 1)
  assert.deepEqual(result, packet)
  for (const [status, reason] of [[404, "missing"], [403, "limited"], [429, "limited"], [500, "network"]]) {
    await assert.rejects(readRoom("a/b", signal, async () => ({ status })), { message: reason })
  }
})

test("a timeout while reading the response is a connection issue, not corrupt room data", async () => {
  const controller = new AbortController()
  await assert.rejects(readRoom("demo/room", controller.signal, async () => ({
    ok: true,
    json: async () => {
      controller.abort()
      throw controller.signal.reason
    }
  })), /network/)
})

test("only v1 offline or complete, well-formed encrypted envelopes are accepted", () => {
  assert.equal(parsePacket(api({ v: 1, offline: true })), null)
  for (const data of [
    {}, { ...api(wrapped), type: "symlink" }, { ...api(wrapped), encoding: "utf8" },
    { ...api(wrapped), content: "!bad" }, api({ ...wrapped, v: 2 }), api({ ...wrapped, offline: true }),
    api({ ...wrapped, salt: base64(randomBytes(15)) }), api({ ...wrapped, iv: base64(randomBytes(11)) }),
    api({ ...wrapped, ciphertext: base64(randomBytes(16)) }), api({ ...wrapped, ciphertext: "x".repeat(9000) }),
    api({ ...wrapped, salt: "!!!!" }), api({ v: 1, offline: false })
  ]) assert.throws(() => parsePacket(data))
})

test("real Web Crypto round trip preserves UTF-8 spaces and combining characters", async () => {
  const key = await importPassword(pass)
  assert.equal(key.extractable, false)
  assert.deepEqual(await decrypt(packet, key), original)
  for (const wrong of [pass.trim(), pass.normalize("NFC")]) {
    await assert.rejects(decrypt(packet, await importPassword(wrong)), /auth/)
  }
  const corrupt = structuredClone(packet)
  corrupt.ciphertext[0] ^= 1
  await assert.rejects(decrypt(corrupt, key), /auth/)
})

test("rejects malformed codes, non-integer or future times and invalid or expired TTLs", () => {
  for (const code of ["TEST", "X".repeat(32), "1234-ABCD"]) {
    checkPayload({ ...original, code, expires: now + 7380 }, now * 1000)
  }
  for (const patch of [
    { code: "abc" }, { code: "a".repeat(33) }, { code: "<script>" }, { code: "ABC_" },
    { code: 1234 }, { code: "AB\nC" }, { updated: now + 0.5 }, { expires: String(now + 10) },
    { updated: now + 1 }, { expires: now }, { expires: now - 1 }, { expires: now + 7381 }
  ]) assert.throws(() => checkPayload({ ...original, ...patch }, now * 1000))
  assert.throws(() => checkPayload(original, original.expires * 1000), /expired/)
})

function setup() {
  const s = { time: now * 1000, reads: 0, response: packet }
  s.room = new Room(() => {}, async () => {
    s.reads++
    if (s.response instanceof Error) throw s.response
    return s.response
  }, () => s.time)
  return s
}

test("manual refresh throttling, periodic checks, HTTP rate limits and hourly maximum", async () => {
  const s = setup()
  await s.room.select("demo/room")
  for (let i = 0; i < 100; i++) await s.room.tick(true)
  assert.equal(s.reads, 1)
  s.time += 89999
  await s.room.tick()
  assert.equal(s.reads, 1)
  s.time++
  await s.room.tick()
  assert.equal(s.reads, 2)
  s.response = Object.assign(new Error("limited"), { wait: 120000 })
  s.time += 12000
  await s.room.tick(true)
  assert.equal(s.room.status, "limited")
  s.response = null
  s.time += 119999
  await s.room.tick(true)
  assert.equal(s.reads, 3)
  for (let i = 0; i < 70; i++) {
    s.time += 12000
    await s.room.tick(true)
  }
  assert.equal(s.reads, 50)
})

test("refresh rotates authenticated codes and clears them on offline, exception or disconnect", async () => {
  const s = setup()
  await s.room.select("demo/room")
  assert.equal(s.room.status, "locked")
  await s.room.unlock(pass)
  assert.deepEqual(s.room.invite, original)
  s.response = parsePacket(api(encrypt({ ...original, code: "TEST-next" }, pass)))
  s.time += 90000
  await s.room.tick()
  assert.equal(s.room.invite.code, "TEST-next")
  s.response = null
  s.time += 12000
  await s.room.tick(true)
  assert.equal(s.room.status, "offline")
  assert.equal(s.room.invite, null)

  for (const offline of [false, true]) {
    s.response = packet
    s.time += 12000
    await s.room.tick(true)
    await s.room.unlock(pass)
    assert.ok(s.room.invite)
    s.response = new Error("network")
    s.time += 12000
    if (offline) s.room.connection(false)
    else await s.room.tick(true)
    assert.equal(s.room.status, "network")
    assert.equal(s.room.invite, null)
  }
})

test("hidden tab does not poll or expose a code, including the first frame on resume", async () => {
  const s = setup()
  await s.room.select("demo/room")
  await s.room.unlock(pass)
  s.room.visibility(false)
  assert.equal(s.room.invite, null)
  s.time += 190000
  await s.room.tick()
  assert.equal(s.reads, 1)
  assert.equal(s.room.status, "expired")
  const shown = []
  s.room.change = () => shown.push(s.room.invite)
  await s.room.visibility(true)
  assert.equal(shown.some(Boolean), false)
})

test("wrong key, user lock, stale decryption and stale network completion cannot reveal a code", async () => {
  const s = setup()
  await s.room.select("demo/room")
  await s.room.unlock(pass)
  await s.room.unlock("wrong")
  assert.equal(s.room.status, "auth")
  assert.equal(s.room.invite, null)
  const decrypting = s.room.unlock(pass)
  s.room.lock()
  await decrypting
  assert.equal(s.room.status, "locked")
  assert.equal(s.room.invite, null)

  let finish
  s.room.read = () => new Promise(resolve => { finish = resolve })
  s.time += 12000
  const request = s.room.tick(true)
  s.room.select("demo/other")
  finish(packet)
  await request
  assert.equal(s.room.repo, "demo/other")
  assert.equal(s.room.status, "loading")
  assert.equal(s.room.invite, null)
})

test("a sleeping tab checks an overdue room before showing or copying the old invite", async () => {
  const s = setup()
  await s.room.select("demo/room")
  await s.room.unlock(pass)
  await s.room.visibility(false)
  s.time += 91000
  let finish
  s.room.read = () => new Promise(resolve => { finish = resolve })
  let displayed = false
  s.room.change = () => { displayed ||= Boolean(s.room.invite) }
  const resume = s.room.visibility(true)
  const copyable = Boolean(s.room.invite)
  finish(null)
  await resume
  assert.equal(displayed, false)
  assert.equal(copyable, false)
  assert.equal(s.room.status, "offline")
  assert.equal(s.room.invite, null)
})

test("the same expired packet stays expired until the host publishes a different invite", async () => {
  const s = setup()
  await s.room.select("demo/room")
  await s.room.unlock(pass)
  s.time = original.expires * 1000
  s.response = structuredClone(packet)
  await s.room.tick()
  assert.equal(s.room.status, "expired")
  assert.equal(s.room.invite, null)
  s.time += 90000
  s.response = parsePacket(api(encrypt({ ...original, updated: now + 270, expires: now + 450 }, pass)))
  await s.room.tick()
  assert.equal(s.room.status, "locked")
  assert.equal(s.room.invite, null)
  await s.room.unlock(pass)
  assert.equal(s.room.invite.expires, now + 450)
})

test("a first unlock after expiry does not prompt for the same expired room again", async () => {
  const s = setup()
  s.time = original.expires * 1000
  await s.room.select("demo/room")
  await s.room.unlock(pass)
  assert.equal(s.room.status, "expired")
  s.time += 90000
  await s.room.tick()
  assert.equal(s.room.status, "expired")
  assert.equal(s.room.canLock, false)
})

test("locking during a resumed refresh invalidates both the old packet and late completion", async () => {
  const s = setup()
  await s.room.select("demo/room")
  await s.room.unlock(pass)
  await s.room.visibility(false)
  s.time += 91000
  const read = s.room.read
  let finish
  s.room.read = () => new Promise(resolve => { finish = resolve })
  const resume = s.room.visibility(true)
  const canLock = s.room.canLock
  s.room.lock()
  finish(packet)
  await resume
  assert.equal(canLock, true)
  assert.equal(s.room.canLock, false)
  await s.room.unlock(pass)
  assert.equal(s.room.invite, null)
  s.room.read = read
  s.time += 3000
  await s.room.tick()
  assert.equal(s.room.status, "locked")
  assert.equal(s.room.invite, null)
})

test("an invite cannot be copied in the interval between a clock rollback and the next tick", async () => {
  const s = setup()
  await s.room.select("demo/room")
  await s.room.unlock(pass)
  s.time += 30000
  await s.room.tick()
  s.time -= 10000
  assert.equal(Boolean(s.room.invite), false)
  await s.room.tick()
  assert.equal(s.room.status, "clock")
})
