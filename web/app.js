import { Room, validRepo } from "./room.js"

const text = {
  zh: {
    page: "联机邀请码", eyebrow: "幻兽帕鲁联机", title: "加入好友的世界",
    intro: "输入房主发给你的仓库名。收到完整的房间链接，可以直接打开链接。",
    repoLabel: "房主的 GitHub 公开仓库", select: "打开房间", change: "更换",
    invalid: "请按 owner/repo 格式填写仓库名。不要填写网址或口令。",
    password: "房间口令", show: "查看邀请码", private: "口令只在本页用于解密，不会上传。无需登录 GitHub。",
    copy: "复制邀请码", hide: "隐藏并锁定", copied: "已复制，可以回游戏粘贴了。",
    copyFailed: "浏览器未允许复制。请选中上方邀请码手动复制。",
    updated: "更新于", expiry: "有效至", source: "开源项目与安装说明",
    refresh: "刷新", retry: "重试", offlineWait: "等待网络恢复", auto: "秒后刷新",
    status: {
      loading: ["正在读取房间信息…"],
      locked: ["房间已加密", "向房主索取口令，解密后即可查看房间状态。"],
      unlocking: ["正在本机解密…"],
      online: ["房间在线"],
      offline: ["房间已关闭", "等房主再次开房，页面会自动检查。"],
      expired: ["邀请码已过期", "请等房主更新邀请码。"],
      missing: ["找不到房间", "确认仓库名填写正确，并请房主检查公开仓库中是否已有房间文件。"],
      limited: ["请求过于频繁", "GitHub 暂时限制了访问，稍后会自动重试。"],
      network: ["暂时无法连接", "请检查网络连接后重试。"],
      auth: ["解密失败", "请核对口令的大小写和空格。也可以刷新后再试。"],
      format: ["房间数据异常", "请房主检查发布工具的版本和房间文件。"],
      clock: ["设备时间不一致", "请核对设备的日期和时间，然后重试。"],
      unsupported: ["浏览器不支持本地解密", "请使用新版浏览器，通过 HTTPS 打开房主分享的链接。"]
    }
  },
  en: {
    page: "Invite code", eyebrow: "Palworld co-op", title: "Join a friend’s world",
    intro: "Enter the repository name from your host. If you have a full room link, just open it.",
    repoLabel: "Host’s public GitHub repository", select: "Open room", change: "Change",
    invalid: "Use owner/repo. Leave out the URL and passphrase.",
    password: "Room passphrase", show: "Show invite code", private: "Your passphrase stays in this tab. No GitHub sign-in needed.",
    copy: "Copy invite code", hide: "Hide and lock", copied: "Copied. Paste the code in Palworld.",
    copyFailed: "Clipboard access was blocked. Select the code above to copy it manually.",
    updated: "Updated", expiry: "Expires", source: "Source and installation",
    refresh: "Refresh", retry: "Retry", offlineWait: "Waiting for a connection", auto: "s until refresh",
    status: {
      loading: ["Checking the room…"],
      locked: ["Encrypted room", "Ask your host for the passphrase to check the room status."],
      unlocking: ["Decrypting on this device…"],
      online: ["Room online"],
      offline: ["Room closed", "We’ll check again automatically in case your host reopens it."],
      expired: ["Invite expired", "Wait for the host to update the invite."],
      missing: ["Room not found", "Check the repository name and ask your host to confirm the room file is public."],
      limited: ["Too many requests", "GitHub has paused requests. We’ll retry automatically."],
      network: ["Can’t reach the room", "Check your connection and try again."],
      auth: ["Couldn’t decrypt", "Check capitalization and spaces in the passphrase, or refresh and try again."],
      format: ["Invalid room data", "Ask your host to check the room file and publisher version."],
      clock: ["Clock mismatch", "Check your device’s date and time, then try again."],
      unsupported: ["Decryption unavailable", "Open the room link over HTTPS in a current browser."]
    }
  }
}

const $ = id => document.getElementById(id)
const errors = new Set(["auth", "format", "network", "unsupported", "clock", "missing", "limited"])
const room = new Room(render)
let language = /^zh/i.test(navigator.language) ? "zh" : "en"
let t = text[language]
let clockFormat
let expiryTimer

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
  const state = room.status
  const invite = room.invite
  const canUnlock = room.visible && (state === "locked" || state === "auth")
  clearTimeout(expiryTimer)
  $("code").textContent = invite?.code ?? ""
  setTime("updated", invite?.updated)
  setTime("expiry", invite?.expires)
  $("result").hidden = !invite
  $("notice").textContent = ""
  $("hide").hidden = !invite && state !== "unlocking"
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
window.addEventListener("pageshow", event => { if (event.persisted) route() })
document.addEventListener("visibilitychange", () => room.visibility(!document.hidden))

room.visible = !document.hidden
room.connected = navigator.onLine !== false
translate(language)
route()
setInterval(() => {
  room.tick()
  countdown()
}, 1000)
