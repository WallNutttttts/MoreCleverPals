// The catalogue and recipes are shared. Only ownership spans multiple plans.
const order = new Intl.Collator("en", { numeric: true, sensitivity: "base" })

function normalize(value) {
  return String(value ?? "").normalize("NFKC").toLowerCase()
    .replace(/[^\p{L}\p{N}]+/gu, "").replace(/^0+(?=\d)/, "")
}

function record(value) {
  return value !== null && typeof value === "object" && !Array.isArray(value)
}

// Adding child -> parents closes a cycle exactly when a parent already
// reaches child. Include saved branches even when the UI has collapsed them.
function cyclic(plan, child, pair) {
  if (!plan?.has(pair.a) && !plan?.has(pair.b)) return false
  const stack = [pair.a, pair.b]
  const visited = new Set()
  while (stack.length) {
    const id = stack.pop()
    if (id === child) return true
    const next = plan.get(id)
    if (!next || visited.has(id)) continue
    visited.add(id)
    stack.push(next.a, next.b)
  }
  return false
}

export function createPlanner(pals, recipes, saved) {
  const index = pals.map(pal => ({
    pal, names: [pal.dex, pal.zh, pal.en, pal.id].map(normalize).filter(Boolean)
  })).sort((a, b) => order.compare(a.pal.dex, b.pal.dex) || order.compare(a.pal.id, b.pal.id))
  const rank = new Map(index.map(({ pal }, i) => [pal.id, i]))
  const recipesByChild = new Map()
  for (const [child, a, b] of recipes) {
    if (!rank.has(child) || !rank.has(a) || !rank.has(b) || child === a || child === b) continue
    if (!recipesByChild.has(child)) recipesByChild.set(child, new Map())
    const pairs = recipesByChild.get(child)
    // Stable across catalogue updates and swapped or duplicate source rows.
    const key = [a, b].sort().map(encodeURIComponent).join("+")
    if (!pairs.has(key)) pairs.set(key, Object.freeze({ a, b, key }))
  }

  function search(query) {
    const term = normalize(query)
    const exact = [], prefix = [], partial = []
    for (const { pal, names } of index) {
      if (!term || names.includes(term)) exact.push(pal)
      else if (names.some(name => name.startsWith(term))) prefix.push(pal)
      else if (names.some(name => name.includes(term))) partial.push(pal)
    }
    return exact.concat(prefix, partial)
  }

  const plans = new Map()
  function select(root, id, key) {
    if (!rank.has(root) || !rank.has(id)) return false
    const plan = plans.get(root)
    if (key === null) {
      plan?.delete(id)
      if (!plan?.size) plans.delete(root)
      return true
    }
    const pair = recipesByChild.get(id)?.get(key)
    if (!pair || cyclic(plan, id, pair)) return false
    if (!plan) plans.set(root, new Map())
    plans.get(root).set(id, pair)
    return true
  }

  // Only import known IDs and current recipe keys. Reuse the interactive
  // validator so a malformed or outdated snapshot cannot introduce a cycle.
  const read = key => record(saved) && Object.hasOwn(saved, key) ? saved[key] : undefined
  const known = ids => Array.isArray(ids) ? ids.filter(id => rank.has(id)) : []
  const owned = new Set(known(read("owned")))
  let history = [...new Set(known(read("history")))]
  let target = ""
  function setTarget(id) {
    if (id !== "" && !rank.has(id)) return false
    target = id
    if (id) history = [id, ...history.filter(item => item !== id)]
    return true
  }
  setTarget(read("target"))
  const previous = read("plans")
  if (record(previous)) {
    for (const [root, choices] of Object.entries(previous)) {
      if (!rank.has(root) || !record(choices)) continue
      for (const [id, key] of Object.entries(choices)) {
        if (typeof key === "string") select(root, id, key)
      }
    }
  }

  // Use only completed generations as parents. Each intermediate species
  // keeps one shallow route, so shared ancestors have identical choices.
  function paths(id, limit = 5) {
    const roots = recipesByChild.get(id)
    if (!roots || !owned.size || owned.has(id) || !Number.isInteger(limit) || limit < 1) return []
    const seed = { depth: 0, steps: new Map() }
    const reached = new Map([...owned].map(parent => [parent, seed]))
    const results = []
    function combine(child, pair) {
      const left = reached.get(pair.a), right = reached.get(pair.b)
      if (!left || !right) return null
      const steps = new Map(left.steps)
      for (const [species, via] of right.steps) steps.set(species, via)
      steps.set(child, pair)
      return { depth: 1 + Math.max(left.depth, right.depth), steps }
    }
    for (let generation = 1; ; generation++) {
      for (const pair of roots.values()) {
        const route = combine(id, pair)
        if (!route || route.depth !== generation) continue
        const steps = [...route.steps].map(([id, via]) => ({ id, ...via }))
        const path = { ...pair, depth: generation, steps }
        if (!plans.has(id) || pathPlan(id, path)) results.push(path)
      }
      if (results.length >= limit) break
      const next = new Map()
      for (const [child, pairs] of recipesByChild) {
        if (child === id || reached.has(child)) continue
        let best
        for (const pair of pairs.values()) {
          const route = combine(child, pair)
          if (route && (!best || route.steps.size < best.steps.size)) best = route
        }
        if (best) next.set(child, best)
      }
      if (!next.size) break
      for (const [child, route] of next) reached.set(child, route)
    }
    return results.sort((x, y) => x.depth - y.depth || x.steps.length - y.steps.length
      || rank.get(x.a) - rank.get(y.a) || rank.get(x.b) - rank.get(y.b)).slice(0, limit)
  }

  // Recheck against current ownership and catalogue, including branches
  // retained from earlier edits. Publish the copy only after every check.
  function pathPlan(root, path) {
    if (!root || !record(path) || !Array.isArray(path.steps)) return null
    const steps = path.steps
    if (!steps.length || steps.length > rank.size) return null
    const last = steps[steps.length - 1]
    if (last?.id !== root || path.key !== last.key || path.a !== last.a || path.b !== last.b) return null
    const next = new Map(plans.get(root))
    const depth = new Map([...owned].map(id => [id, 0]))
    for (const step of steps) {
      if (!record(step) || depth.has(step.id)) return null
      const pair = recipesByChild.get(step.id)?.get(step.key)
      if (!pair || pair.a !== step.a || pair.b !== step.b
        || !depth.has(pair.a) || !depth.has(pair.b)) return null
      depth.set(step.id, 1 + Math.max(depth.get(pair.a), depth.get(pair.b)))
      next.set(step.id, pair)
    }
    if (path.depth !== depth.get(root)) return null
    const required = new Set([root])
    for (let i = steps.length - 1; i >= 0; i--) {
      const { id, a, b } = steps[i]
      if (!required.delete(id) || cyclic(next, id, next.get(id))) return null
      required.add(a)
      required.add(b)
    }
    return next
  }

  const score = pair => Number(owned.has(pair.a)) + Number(owned.has(pair.b))
  return {
    search, setTarget, owned, paths,
    applyPath(path) {
      const plan = pathPlan(target, path)
      if (!plan) return false
      plans.set(target, plan)
      return true
    },
    get target() { return target },
    get history() { return history.slice() },
    toggle(id) {
      if (!rank.has(id) || owned.delete(id)) return false
      owned.add(id)
      return true
    },
    options(id) {
      const pairs = recipesByChild.get(id)
      if (!pairs) return []
      const plan = plans.get(target)
      return [...pairs.values()].filter(pair => !cyclic(plan, id, pair))
        .sort((x, y) => score(y) - score(x) || rank.get(x.a) - rank.get(y.a)
          || rank.get(x.b) - rank.get(y.b))
    },
    selected(id) { return plans.get(target)?.get(id) ?? null },
    choose(id, key) { return select(target, id, key) },
    snapshot() {
      return {
        target, history: history.slice(), owned: [...owned],
        plans: Object.fromEntries([...plans].map(([root, choices]) => [
          root, Object.fromEntries([...choices].map(([id, pair]) => [id, pair.key]))
        ]))
      }
    }
  }
}
