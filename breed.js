import { pals, recipes } from "./pals.js"
import { createPlanner } from "./planner.js"
import { validRepo } from "./room.js"

const copy = {
  zh: {
    roomTab: "房间码", breedTab: "繁育树", owned: "已拥有", goal: "当前目标", pairs: "亲本组合", steps: "繁育步骤",
    book: "我的帕鲁", ownedOnly: "只看已拥有", search: "搜索图鉴编号、帕鲁名称或 ID", routeFilter: "按亲本名称或编号筛选",
    hint: "点帕鲁选亲本，勾选已获得的帕鲁。", info: "使用说明", close: "关闭",
    dataSource: "图鉴与配对数据", versionSource: "版本核对", sampleSource: "配对抽查",
    iconSource: "帕鲁图标", rights: "非官方工具，游戏图像版权归 Pocketpair 及各原权利人所有。",
    guide: "搜索目标后会预选一组亲本。点击树中的帕鲁即可继续向下选亲本，或切换已有路线。组合优先显示已拥有的亲本。按繁育步骤从下往上完成，每获得一种就勾选一次。取消勾选可展开原来的分支。持有记录按种类共享，请自行确认实际数量和性别。",
    limits: "数据参考 Palworld 1.1。只列出不需要预先拥有目标的组合，排除循环路线。奥沧鲸和枯星龙不列为亲本。金色皮皮鸡和花叶泥泥以 003B、012B 区分。普通配对需要一公一母，有性别标记时按标记配对。",
    route: "选亲本", switch: "换路线", yes: "已获得", mark: "我有了", ready: "可繁育",
    waiting: "待备齐", marked: "已标记", unmarked: "已取消", next: "下一页", prev: "上一页",
    zoomIn: "放大", zoomOut: "缩小", reset: "适应画布", center: "定位到当前帕鲁",
    saved: "路线和勾选进度仅保存在此浏览器。", unsaved: "浏览器无法保存，请在离开前记录进度。",
    none: "没有匹配的帕鲁", noMatch: "当前组合里没有匹配的亲本。", progress: "已获得", count: n => n + " 种组合",
    done: "目标已获得", obtained: "已获得这只帕鲁，下面的分支已收起。取消勾选后可继续规划。",
    noPair: "暂无可从其他帕鲁开始的路线。可先通过其他方式取得，再勾选「我有了」。",
    first: "先准备", step: "繁育顺序", pairBoth: "需要一公一母", special: "按标记的性别配对", remove: "取消这组亲本",
    missing: "还没有标记已拥有的帕鲁。", recentHelp: "最近目标与推荐",
    auto: "从已有出发", manage: "调整已拥有的帕鲁", apply: "使用此路线",
    autoGuide: "以下路线从你已拥有的帕鲁开始，优先列出代数较少的方案。选中后将更新树中对应的亲本。请在游戏内核对性别。",
    unreachable: "当前持有的帕鲁无法组成完整路线。可以补充已有帕鲁，或在繁育树中手动选择亲本。",
    path: (i,d,n) => "路线 " + i + " · " + d + " 代 · " + n + " 步"
  },
  en: {
    roomTab: "Room code", breedTab: "Breeding tree", owned: "Owned", goal: "Target", pairs: "Parent pairs", steps: "Steps",
    book: "My Pals", ownedOnly: "Owned only", search: "Search by Paldeck number, name or ID", routeFilter: "Filter by parent name or ID",
    hint: "Select a Pal to choose parents. Check off Pals you have.", info: "How to use", close: "Close",
    dataSource: "Pal and breeding data", versionSource: "Version check", sampleSource: "Pairing spot checks",
    iconSource: "Pal portraits", rights: "Unofficial tool. Game artwork belongs to Pocketpair and the respective rights holders.",
    guide: "Searching for a target selects an initial pair. Select any Pal in the tree to choose or switch its parents. Pairs using Pals you own come first. Follow Steps from the bottom generation up. Checking a Pal folds its branch. Uncheck to recover the branch. Ownership is shared by species. Check actual counts and sexes in game.",
    limits: "Based on Palworld 1.1. Routes that require owning the target or cause cycles are excluded. Panthalus and Astralym are excluded as parents. 003B and 012B distinguish Gold Chikipi and Flower Gumoss. Each pair needs one male and one female. Follow sex symbols when shown.",
    route: "Parents", switch: "Change", yes: "Owned", mark: "I have it", ready: "Ready",
    waiting: "Waiting", marked: "Added", unmarked: "Removed", next: "Next page", prev: "Previous page",
    zoomIn: "Zoom in", zoomOut: "Zoom out", reset: "Fit tree", center: "Center selected Pal",
    saved: "Plans and progress stay in this browser.", unsaved: "Browser storage unavailable. Changes may be lost on exit.",
    none: "No matching Pals", noMatch: "No matching parents for this Pal.", progress: "owned", count: n => n + (n === 1 ? " pair" : " pairs"),
    done: "Target obtained", obtained: "You own this Pal. Uncheck it to reopen its branch and choose parents.",
    noPair: "No route from other Pals is available. Obtain this Pal another way, then check “I have it”.",
    first: "Gather first", step: "Breeding order", pairBoth: "One male and one female", special: "Use the sexes shown", remove: "Remove this pair",
    missing: "No Pals marked as owned yet.", recentHelp: "Recent and suggested targets",
    auto: "Find paths", manage: "Manage owned Pals", apply: "Use this path",
    autoGuide: "These paths start with Pals you own. Paths with fewer generations appear first. Applying a path updates the relevant pairs. Check sexes in game.",
    unreachable: "No complete path from your current Pals. Add more Pals or pick parents manually in the tree.",
    path: (i,d,n) => "Path " + i + " · " + d + (d===1 ? " generation" : " generations") + " · " + n + (n===1 ? " step" : " steps")
  }
}

const $ = id => document.getElementById(id)
const catalog = new Map(pals.map(p => [p.id, p]))
const key = "MoreCleverPals.breeding.v1"
const locale = new URLSearchParams(location.search).get("lang")
let language = ["en", "zh"].includes(locale) ? locale : /^zh/i.test(navigator.language) ? "zh" : "en"
let t = copy[language], saved, writable = true
try { saved = JSON.parse(localStorage.getItem(key)) } catch { writable = false }
const plan = createPlanner(pals, recipes, saved)
const has = id => plan.owned.has(id)
const name = id => catalog.get(id)[language]
const dex = id => {
  const n = catalog.get(id).dex
  return n ? "#" + n.replace(/^\d+/, digits => digits.padStart(3, "0")) : "EX"
}
let focus, tab = "pairs", page = 0, matches = [], cursor = 0, onlyOwned = false
const pageSize = 5
const sizes = [50, 65, 80, 90, 100, 115, 130]
let zoom = sizes.indexOf(100), fit = true
const tree = $("tree"), viewport = $("viewport")

function el(tag, cls, text) {
  const n = document.createElement(tag)
  if (cls) n.className = cls
  if (text != null) n.textContent = text
  return n
}
function icon(id) {
  const svg = document.createElementNS("http://www.w3.org/2000/svg", "svg")
  const use = document.createElementNS(svg.namespaceURI, "use")
  svg.setAttribute("aria-hidden", "true")
  use.setAttribute("href", "#" + id)
  svg.append(use)
  return svg
}
function button(cls, fn, label, title) {
  const b = el("button", cls, label)
  b.type = "button"
  if (title) b.title = title
  b.addEventListener("click", fn)
  return b
}
function pressed(node, yes) {
  node.setAttribute("aria-pressed", String(yes))
  return node
}
function portrait(id) {
  const img = el("img","portrait")
  img.alt = ""
  img.draggable = false
  img.loading = "lazy"
  img.decoding = "async"
  img.width = img.height = 100
  img.addEventListener("error", () => { img.hidden = true }, {once:true})
  img.src = "./portraits/" + encodeURIComponent(id) + ".png"
  return img
}
function badge(id, gender = "") {
  const part = el("span", "pal" + (has(id) ? " have" : ""))
  part.title = name(id) + " · " + catalog.get(id).id
  const legend = el("span", "legend")
  const top = el("span", "number", dex(id))
  if (gender) top.append(el("b", gender === "♂" ? "male" : "female", " " + gender))
  if (has(id)) top.append(icon("tick"))
  legend.append(top, el("strong", "", name(id)))
  part.append(portrait(id), legend)
  return part
}
function sexes(id) {
  if (id === "FoxMage_Dark") return ["♂", "♀"]
  if (id === "CatMage_Fire") return ["♀", "♂"]
  return ["", ""]
}
function save() {
  try {
    localStorage.setItem(key, JSON.stringify(plan.snapshot()))
    writable = true
  } catch { writable = false }
  storageText()
}
function storageText() {
  $("saveStatus").textContent = writable ? t.saved : t.unsaved
  $("saveStatus").classList.toggle("warning", !writable)
}
function options(id) {
  const score = r => Number(has(r.a)) + Number(has(r.b))
  const level = r => Math.max(catalog.get(r.a).minLevel ?? 999, catalog.get(r.b).minLevel ?? 999)
  // Use wild level only as a tie-breaker, never to infer a recipe.
  return plan.options(id).sort((x,y) => score(y)-score(x) || level(x)-level(y))
}
function setTarget(id) {
  if (!plan.setTarget(id)) return
  if (!plan.selected(id)) {
    const first = options(id)[0]
    if (first) plan.choose(id,first.key)
  }
  focus = id
  resetFilter()
  tab = "pairs"
  $("search").value = ""
  hideSearch()
  render(true)
  save()
}
function resetFilter() {
  page = 0
  $("routeFilter").value = ""
}
function pick(id, reveal = false) {
  focus = id
  tab = "pairs"
  resetFilter()
  render(true)
  if (reveal && matchMedia("(max-width: 900px)").matches) $("sidebar").scrollIntoView({block:"start"})
}
function choose(pair) {
  if (!plan.choose(focus, pair?.key ?? null)) return
  resetFilter()
  save()
  render(true)
  if (matchMedia("(max-width: 900px)").matches) viewport.scrollIntoView({block:"center"})
}
function toggle(id) {
  const have = plan.toggle(id)
  $("statusText").textContent = (have ? t.marked : t.unmarked) + " · " + name(id)
  save()
  render()
}
function mark(id) {
  const b = pressed(button("mark", () => toggle(id)), has(id))
  b.setAttribute("aria-label", (has(id) ? t.yes : t.mark) + " · " + name(id))
  b.append(icon("tick"), el("span", "", has(id) ? t.yes : t.mark))
  return b
}

// A shared ancestor has one plan. Draw further occurrences as leaves so
// a crossed pedigree cannot expand exponentially or duplicate a task.
function drawTree() {
  const seen = new Set(), steps = [], gather = []
  function branch(id, gender = "") {
    const section = el("div", "branch")
    const node = el("div", "node" + (id === focus ? " active" : "") + (has(id) ? " owned" : ""))
    node.dataset.id = id
    const action = button("node-name", () => pick(id,true))
    action.append(badge(id,gender))
    action.setAttribute("aria-pressed",String(id === focus))
    const pair = plan.selected(id)
    const buttons = el("div","node-bottom")
    buttons.append(mark(id))
    if (!has(id)) buttons.append(button("pick", () => pick(id,true), pair ? t.switch : t.route))
    node.append(action, buttons)
    section.append(node)
    if (seen.has(id)) return section
    seen.add(id)
    if (has(id)) return section
    if (pair) {
      const fork = el("div", "fork")
      const [a,b] = sexes(id)
      fork.append(branch(pair.a,a),branch(pair.b,b))
      section.append(fork)
      steps.push({id,pair})
    } else gather.push(id)
    return section
  }
  const root = branch(plan.target)
  if (!seen.has(focus)) { focus = plan.target; resetFilter(); return drawTree() }
  tree.replaceChildren(root)
  if (fit) {
    tree.dataset.zoom = 100
    const rect = root.getBoundingClientRect()
    const factor = Math.min(viewport.clientWidth/(rect.width+18), viewport.clientHeight/(rect.height+34))
    zoom = sizes.findLastIndex(s => s <= Math.max(65, Math.min(100, factor*100)))
  }
  tree.dataset.zoom = sizes[zoom]
  $("scale").textContent = sizes[zoom] + "%"
  $("minus").disabled = zoom === 0
  $("plus").disabled = zoom === sizes.length-1
  $("target").textContent = name(plan.target) + "  " + dex(plan.target)
  const complete = [...seen].filter(has).length
  $("bar").max = seen.size
  $("bar").value = complete
  $("progress").textContent = has(plan.target) ? t.done : complete + " / " + seen.size + " " + t.progress
  $("bar").setAttribute("aria-label", $("progress").textContent)
  return {steps,gather}
}

function center() {
  const selected = tree.querySelector(".active")
  if (!selected) return
  const item = selected.getBoundingClientRect(), box = viewport.getBoundingClientRect()
  viewport.scrollLeft += item.left + item.width / 2 - box.left - box.width / 2
  if (focus === plan.target) viewport.scrollTop = 0
  else viewport.scrollTop += item.top - box.top - 22
}
function renderPairs() {
  const chosen = plan.selected(focus)
  const all = options(focus)
  let rows = all
  const query = $("routeFilter").value.trim()
  if (query) {
    const ids = new Set(plan.search(query).map(p => p.id))
    rows = rows.filter(r => ids.has(r.a) || ids.has(r.b))
  }
  // Pin the chosen combination when switching tabs or reopening a plan.
  if (chosen) {
    const pos = rows.findIndex(r => r.key === chosen.key)
    if (pos > 0) rows.unshift(...rows.splice(pos,1))
  }
  $("focusName").textContent = name(focus) + " " + dex(focus)
  $("routeCount").textContent = has(focus) ? t.yes : t.count(rows.length)
  $("routeFilter").parentElement.hidden = has(focus) || !all.length
  const list = $("pairs")
  list.replaceChildren()
  const total = Math.ceil(rows.length/pageSize)
  page = Math.max(0, Math.min(total-1,page))
  $("page").parentElement.hidden = has(focus) || total < 2
  $("page").textContent = (page+1) + " / " + total
  $("prev").disabled = page === 0
  $("next").disabled = page+1 >= total
  if (has(focus) || !rows.length) {
    list.append(el("p","empty", has(focus) ? t.obtained : all.length ? t.noMatch : t.noPair))
    if (!all.length || has(focus)) list.append(mark(focus))
    return
  }
  const [genderA,genderB] = sexes(focus)
  for (const r of rows.slice(page*pageSize, (page+1)*pageSize)) {
    const selected = r.key === chosen?.key
    const b = pressed(button("pair", () => choose(r), "", genderA ? t.special : t.pairBoth),selected)
    b.dataset.key = r.key
    b.append(badge(r.a,genderA),el("span","cross","+"),badge(r.b,genderB))
    const check = el("span","radio")
    if (selected) check.append(icon("tick"))
    b.append(check)
    list.append(b)
  }
  if (chosen && focus !== plan.target) list.append(button("clear-pair", () => choose(null), t.remove))
}
function renderSteps({steps,gather}) {
  const list = $("steps")
  list.replaceChildren()
  if (has(plan.target)) {
    list.append(el("h2","", t.done),badge(plan.target),mark(plan.target))
    return
  }
  if (gather.length) list.append(el("h3","",t.first))
  for (const id of gather) {
    const row = el("div","step")
    const open = button("open-pal", () => pick(id))
    open.append(badge(id))
    row.append(open,mark(id))
    list.append(row)
  }
  if (steps.length) list.append(el("h3","",t.step))
  steps.forEach(({id,pair},i) => {
    const row = el("div","step")
    const open = button("open-pal", () => pick(id))
    const [ga,gb] = sexes(id)
    const text = el("span","")
    const ready = has(pair.a) && has(pair.b)
    text.append(el("strong","", (i+1) + ". " + name(id)),el("b",ready ? "ready" : "wait",ready ? t.ready : t.waiting),
      el("small","",name(pair.a) + ga + " + " + name(pair.b) + gb))
    open.append(portrait(id), text)
    row.append(open,mark(id))
    list.append(row)
  })
}
function render(move = false) {
  const state = drawTree()
  const showPairs = tab === "pairs"
  $("options").hidden = !showPairs
  $("steps").hidden = showPairs
  pressed($("pairsTab"),showPairs)
  pressed($("stepsTab"),!showPairs)
  $("ownedCount").textContent = plan.owned.size
  if (showPairs) renderPairs()
  else renderSteps(state)
  if (move) center()
}

function hideSearch() {
  $("suggest").hidden = true
  $("search").setAttribute("aria-expanded","false")
  $("search").removeAttribute("aria-activedescendant")
}
function suggestions() {
  const list = $("suggest"), query = $("search").value.trim()
  list.replaceChildren()
  cursor = 0
  if (query) matches = plan.search(query)
  else {
    const ids = new Set([...plan.history,"LazyDragon","Anubis","BirdDragon","GrassMammoth","BirdDragon_Ice"])
    matches = [...ids].map(id => catalog.get(id)).filter(Boolean)
    list.append(el("div","suggest-label",t.recentHelp))
  }
  if (!matches.length) list.append(el("p","empty",t.none))
  for (const [i,p] of matches.entries()) {
    const b = button("suggestion", () => setTarget(p.id))
    b.setAttribute("role","option")
    b.id = "suggestion-" + i
    b.setAttribute("aria-selected",String(i===0))
    b.tabIndex = -1
    b.append(badge(p.id),el("span","alt",language === "zh" ? p.en : p.id))
    list.append(b)
  }
  $("search").setAttribute("aria-expanded","true")
  if (matches.length) $("search").setAttribute("aria-activedescendant","suggestion-0")
  else $("search").removeAttribute("aria-activedescendant")
  list.hidden = false
  list.scrollTop = 0
}
$("search").addEventListener("input",suggestions)
$("search").addEventListener("focus",suggestions)
$("search").addEventListener("click",() => { if ($("suggest").hidden) suggestions() })
$("search").addEventListener("keydown",event => {
  if (event.isComposing) return
  if (event.key === "Escape") { hideSearch(); return }
  if (!["ArrowUp","ArrowDown","Enter"].includes(event.key)) return
  event.preventDefault()
  if ($("suggest").hidden) suggestions()
  if (!matches.length) return
  if (event.key === "Enter") { setTarget(matches[cursor].id); $("search").blur(); return }
  $("suggestion-" + cursor).setAttribute("aria-selected","false")
  cursor = (cursor + matches.length + (event.key==="ArrowDown" ? 1 : -1)) % matches.length
  const b = $("suggestion-" + cursor)
  b.setAttribute("aria-selected","true")
  $("search").setAttribute("aria-activedescendant",b.id)
  b.scrollIntoView({block:"nearest"})
})
for (const event of ["pointerdown","focusin"]) document.addEventListener(event,e => {
  if (!e.target.closest(".target-select")) hideSearch()
})

function collection() {
  const list = $("ownedList")
  const found = plan.search($("ownedSearch").value)
    .filter(p => !onlyOwned || has(p.id))
    .sort((a,b) => Number(!a.dex)-Number(!b.dex))
  pressed($("ownedOnly"),onlyOwned)
  $("collectionCount").textContent = plan.owned.size + " / " + pals.length
  $("collectionPaths").disabled = !plan.owned.size || has(plan.target)
  list.replaceChildren()
  if (!found.length) list.append(el("p","empty",onlyOwned && !plan.owned.size ? t.missing : t.none))
  for (const {id} of found) {
    const b = pressed(button("entry",() => {
      const pos = list.scrollTop
      toggle(id)
      collection()
      list.scrollTop = pos
      const current = [...list.children].find(item => item.dataset.id === id)
      ;(current ?? $("ownedSearch")).focus({preventScroll:true})
    }),has(id))
    b.dataset.id = id
    b.append(badge(id),icon("tick"))
    list.append(b)
  }
}
$("fromOwned").onclick = () => {
  const paths = plan.paths(plan.target)
  $("pathTitle").textContent = t.auto + " · " + name(plan.target)
  $("pathHint").textContent = has(plan.target) ? t.done : paths.length ? t.autoGuide : plan.owned.size ? t.unreachable : t.missing
  const list = $("pathList")
  list.replaceChildren()
  for (const [i,path] of paths.entries()) {
    const card = el("section","path")
    const top = el("div","subheading")
    top.append(el("h3","",t.path(i+1,path.depth,path.steps.length)),button("apply-path",() => {
      if (!plan.applyPath(path)) return
      focus = plan.target
      resetFilter()
      tab = "steps"
      fit = true
      save()
      $("paths").close()
      render(true)
      viewport.scrollIntoView({block:"center"})
    },t.apply))
    const steps = el("ol")
    for (const {id,a,b} of path.steps) {
      const [ga,gb] = sexes(id)
      steps.append(el("li","",name(a) + ga + " + " + name(b) + gb + " → " + name(id)))
    }
    card.append(top,steps)
    list.append(card)
  }
  $("paths").showModal()
  list.scrollTop = 0
}
$("manageOwned").onclick = () => { $("paths").close(); $("ownedBtn").click() }
$("collectionPaths").onclick = () => { $("collection").close(); $("fromOwned").click() }
$("dismiss").onclick = () => $("paths").close()
$("ownedBtn").onclick = () => {
  $("ownedSearch").value = ""
  onlyOwned = false
  collection()
  $("collection").showModal()
  $("ownedList").scrollTop = 0
  $("ownedSearch").focus()
}
$("ownedSearch").oninput = () => { collection(); $("ownedList").scrollTop = 0 }
$("ownedOnly").onclick = () => { onlyOwned = !onlyOwned; collection(); $("ownedList").scrollTop = 0 }
$("close").onclick = () => $("collection").close()
$("pairsTab").onclick = () => { tab = "pairs"; render() }
$("stepsTab").onclick = () => { tab = "steps"; render() }
$("routeFilter").oninput = () => { page = 0; renderPairs() }
$("prev").onclick = () => { page--; renderPairs() }
$("next").onclick = () => { page++; renderPairs() }
$("minus").onclick = () => { fit = false; if (zoom>0) zoom--; render(true) }
$("plus").onclick = () => { fit = false; if (zoom<sizes.length-1) zoom++; render(true) }
$("scale").onclick = () => { fit = true; render(true) }
$("recenter").onclick = center
new ResizeObserver(() => { if (fit && plan.target) { drawTree(); center() } }).observe(viewport)
// Scroll with a touch gesture or drag any blank area with a mouse.
let drag
viewport.onpointerdown = e => {
  if (e.pointerType !== "mouse" || e.button !== 0 || e.target.closest("button")) return
  viewport.setPointerCapture(e.pointerId)
  drag = {x:e.clientX, y:e.clientY, left:viewport.scrollLeft, top:viewport.scrollTop}
}
viewport.onpointermove = e => {
  if (!drag) return
  viewport.scrollLeft = drag.left + drag.x - e.clientX
  viewport.scrollTop = drag.top + drag.y - e.clientY
}
viewport.onlostpointercapture = () => { drag = null }

function translate(lang) {
  t = copy[lang]
  language = lang
  document.documentElement.lang = lang === "zh" ? "zh-Hans" : "en"
  document.title = t.breedTab + " · MoreCleverPals"
  const repo = location.hash.slice(1)
  $("roomLink").href = "./?lang=" + lang + (validRepo(repo) ? "#" + repo : "")
  for (const id of ["zh","en"]) pressed($(id),lang===id)
  for (const e of document.querySelectorAll("[data-t]")) e.textContent = t[e.dataset.t]
  for (const id of ["routeFilter","ownedSearch","search"]) {
    const label = id==="routeFilter" ? t.routeFilter : t.search
    $(id).placeholder = label
    $(id).setAttribute("aria-label",label)
  }
  for (const [id,title] of Object.entries({close:t.close,dismiss:t.close,prev:t.prev,next:t.next,minus:t.zoomOut,
    scale:t.reset,plus:t.zoomIn,recenter:t.center,viewport:t.breedTab})) {
    $(id).setAttribute("aria-label",title)
    if (id !== "viewport") $(id).title = title
  }
  hideSearch()
  storageText()
  if (plan.target) render(true)
}
$("zh").onclick = () => translate("zh")
$("en").onclick = () => translate("en")
focus = plan.target
translate(language)
if (!plan.target) setTarget("LazyDragon")
