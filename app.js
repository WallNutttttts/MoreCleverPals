import { Room, validRepo } from "./room.js"

const text = {
  zh: {
    roomTab: "房间码", breedTab: "繁育树",
    shortcuts: "房间快捷入口", unset: "未设置",
    page: "联机邀请码", eyebrow: "幻兽帕鲁联机", title: "加入好友的世界",
    intro: "请输入房主提供的仓库名。如已收到完整的房间链接，可直接打开。",
    repoLabel: "房主的 GitHub 公开仓库", select: "打开房间", change: "更换",
    invalid: "请按 owner/repo 格式填写仓库名。不要填写网址或口令。",
    password: "房间口令", show: "查看邀请码", private: "口令仅用于本地解密，不会上传。无需登录 GitHub。",
    copy: "复制邀请码", hide: "隐藏并锁定", copied: "邀请码已复制，可在游戏中粘贴。",
    copyFailed: "无法访问剪贴板。请选中上方邀请码手动复制。",
    updated: "更新于", expiry: "有效至", source: "项目源码与安装说明",
    refresh: "刷新", retry: "重试", offlineWait: "等待网络恢复", auto: "秒后刷新",
    status: {
      loading: ["正在读取房间信息…"],
      locked: ["房间已加密", "请输入房主提供的 6 位数字口令。旧版口令仍可使用。"],
      unlocking: ["正在本机解密…"],
      online: ["房间在线"],
      offline: ["房间已关闭", "页面将自动检查房间是否重新开放。"],
      expired: ["邀请码已过期", "请等待房主更新邀请码。"],
      missing: ["找不到房间", "确认仓库名填写正确，并请房主检查公开仓库中是否已有房间文件。"],
      limited: ["请求过于频繁", "GitHub 暂时限制了访问，稍后会自动重试。"],
      network: ["暂时无法连接", "请检查网络连接后重试。"],
      auth: ["解密失败", "请核对房间口令。使用旧版口令时，请保留原有的大小写和空格。"],
      format: ["房间数据异常", "请房主检查发布工具的版本和房间文件。"],
      clock: ["设备时间不一致", "请核对设备的日期和时间，然后重试。"],
      unsupported: ["浏览器不支持本地解密", "请使用新版浏览器，通过 HTTPS 打开房主分享的链接。"]
    }
  },
  en: {
    roomTab: "Room code", breedTab: "Breeding tree",
    shortcuts: "Room shortcuts", unset: "Not set",
    page: "Invite code", eyebrow: "Palworld co-op", title: "Join a friend’s world",
    intro: "Enter the repository name provided by your host. If you received a room link, open it directly.",
    repoLabel: "Host’s public GitHub repository", select: "Open room", change: "Change",
    invalid: "Use owner/repo. Leave out the URL and passphrase.",
    password: "Room passphrase", show: "Show invite code", private: "This page decrypts the invite locally. Your passphrase stays on this device. No GitHub sign-in required.",
    copy: "Copy invite code", hide: "Hide and lock", copied: "Invite code copied. Paste it in Palworld.",
    copyFailed: "Clipboard access was blocked. Select the code above to copy it manually.",
    updated: "Updated", expiry: "Expires", source: "Source and installation",
    refresh: "Refresh", retry: "Retry", offlineWait: "Waiting for a connection", auto: "s until refresh",
    status: {
      loading: ["Checking the room…"],
      locked: ["Encrypted room", "Enter the six-digit passphrase from your host. Earlier passphrases are also supported."],
      unlocking: ["Decrypting on this device…"],
      online: ["Room online"],
      offline: ["Room closed", "This page will automatically check whether the room has reopened."],
      expired: ["Invite expired", "Wait for the host to update the invite."],
      missing: ["Room not found", "Check the repository name and ask your host to confirm the room file is public."],
      limited: ["Too many requests", "GitHub has temporarily limited access. This page will retry automatically."],
      network: ["Connection unavailable", "Check your connection and try again."],
      auth: ["Decryption failed", "Check the room passphrase. For older passphrases, preserve capitalization and spaces."],
      format: ["Invalid room data", "Ask your host to check the room file and publisher version."],
      clock: ["Clock mismatch", "Check your device’s date and time, then try again."],
      unsupported: ["Decryption unavailable", "Open the room link over HTTPS in a current browser."]
    }
  }
}

const $ = id => document.getElementById(id)
const errors = new Set(["auth", "format", "network", "unsupported", "clock", "missing", "limited"])
const room = new Room(render)
const fromLink = new URLSearchParams(location.search).get("lang")
let language = ["en", "zh"].includes(fromLink) ? fromLink : /^zh/i.test(navigator.language) ? "zh" : "en"
let t = text[language]
let clockFormat
let expiryTimer
let shortcuts = []

function renderShortcuts() {
  const group = $("shortcuts")
  if (!group) return
  group.setAttribute("aria-label", t.shortcuts)
  for (let i = 0; i < 3; i++) {
    const slot = shortcuts[i]
    const link = $("shortcut" + (i + 1))
    const enabled = validRepo(slot?.repo)
    const name = slot?.[language]
    link.textContent = enabled ? (typeof name === "string" && name.trim() || slot.repo) : t.unset
    link.setAttribute("aria-disabled", String(!enabled))
    if (enabled) {
      link.href = "#" + slot.repo
      link.title = slot.repo
    }
  }
  group.hidden = false
}

function translate(lang) {
  language = lang
  t = text[lang]
  document.documentElement.lang = lang === "zh" ? "zh-Hans" : "en"
  document.title = t.page + " · MoreCleverPals"
  clockFormat = new Intl.DateTimeFormat(lang === "zh" ? "zh-CN" : "en-US", {
    month: "short", day: "numeric", hour: "2-digit", minute: "2-digit", second: "2-digit",
    hourCycle: "h23"
  })
  for (const item of document.querySelectorAll("[data-t]")) item.textContent = t[item.dataset.t]
  for (const id of ["zh", "en"]) $(id).setAttribute("aria-pressed", String(lang === id))
  renderShortcuts()
  render()
}

function setTime(id, seconds) {
  const value = seconds ? new Date(seconds * 1000) : null
  $(id).textContent = value ? clockFormat.format(value) : ""
  $(id).dateTime = value ? value.toISOString() : ""
}

function countdown() {
  if (!room.repo || !room.visible) return
  $("refresh").disabled = room.busy || !room.connected || room.wait(true) > 0
  $("countdown").textContent = !room.connected ? t.offlineWait
    : room.busy ? "" : room.wait() + (language === "zh" ? " " : "") + t.auto
}

function render() {
  const planner = $("breedLink")
  if (planner) planner.href = "./breed.html?lang=" + language + (validRepo(room.repo) ? "#" + room.repo : "")
  const state = room.status
  const invite = room.invite
  const canUnlock = room.visible && (state === "locked" || state === "auth")
  clearTimeout(expiryTimer)
  $("code").textContent = invite?.code ?? ""
  setTime("updated", invite?.updated)
  setTime("expiry", invite?.expires)
  $("result").hidden = !invite
  $("notice").textContent = ""
  $("hide").hidden = !room.canLock
  $("unlock").hidden = !canUnlock
  if (!room.visible || (!canUnlock && state !== "loading")) $("password").value = ""
  $("choose").hidden = Boolean(room.repo)
  $("room").hidden = !room.repo
  $("invalid").hidden = state !== "invalid"
  $("repo").setAttribute("aria-invalid", String(state === "invalid"))
  $("address").textContent = room.repo
  const [label, detail] = t.status[state] ?? []
  $("status").textContent = label ?? ""
  $("hint").textContent = detail ?? ""
  $("status").dataset.kind = errors.has(state) ? "error"
    : ["expired", "offline"].includes(state) ? "idle" : state
  $("refreshText").textContent = errors.has(state) || state === "expired" ? t.retry : t.refresh
  if (invite) {
    expiryTimer = setTimeout(() => room.tick(), Math.max(0, invite.expires * 1000 - Date.now()))
  }
  countdown()
}

function route() {
  $("password").value = ""
  $("repo").value = ""
  room.select(location.hash.slice(1))
}

$("choose").addEventListener("submit", event => {
  event.preventDefault()
  const repo = $("repo").value.trim()
  if (!validRepo(repo)) {
    $("invalid").hidden = false
    $("repo").setAttribute("aria-invalid", "true")
    $("repo").focus()
    return
  }
  location.hash = repo
})
$("change").addEventListener("click", () => {
  room.select("")
  location.hash = ""
  $("repo").focus()
})
$("unlock").addEventListener("submit", event => {
  event.preventDefault()
  room.unlock($("password").value)
  $("password").value = ""
})
$("hide").addEventListener("click", () => room.lock())
$("refresh").addEventListener("click", () => room.tick(true))
$("copy").addEventListener("click", async () => {
  const invite = room.invite
  if (!invite) return room.tick()
  try {
    await navigator.clipboard.writeText(invite.code)
    if (room.invite === invite) $("notice").textContent = t.copied
  } catch {
    if (room.invite === invite) $("notice").textContent = t.copyFailed
  }
})
for (const id of ["zh", "en"]) $(id).addEventListener("click", () => translate(id))

window.addEventListener("hashchange", route)
window.addEventListener("offline", () => room.connection(false))
window.addEventListener("online", () => room.connection(true))
window.addEventListener("pagehide", () => room.select(""))
window.addEventListener("pageshow", event => {
  if (!event.persisted) return
  room.visible = !document.hidden
  room.connected = navigator.onLine !== false
  route()
})
document.addEventListener("visibilitychange", () => room.visibility(!document.hidden))

room.visible = !document.hidden
room.connected = navigator.onLine !== false
translate(language)
route()
// Keep manual entry and invite links working even if the optional configuration fails to load.
import("./rooms.js").then(config => {
  if (Array.isArray(config.shortcuts)) {
    shortcuts = config.shortcuts
    renderShortcuts()
  }
}, () => {})
setInterval(() => {
  room.tick()
  countdown()
}, 1000)
