// Optional real Chromium smoke test, offline. Install playwright-core and set MCP_CHROMIUM.
const assert = require('node:assert/strict')
const path = require('node:path')
const {execFileSync} = require('node:child_process')
const {chromium} = require('playwright-core')
const base = 'https://test.invalid/'
const repo = 'DemoOwner/room'
const code = 'FAKE-777'
const fixture = '001122'
const packet = JSON.parse(execFileSync(process.env.MCP_PYTHON || 'python', ['-B','-c',
  'import sys,time,json;sys.path.insert(0,"host");import share;print(json.dumps(share.seal("'+ fixture +'",share.Signal("'+ code +'",3),int(time.time())-2)))']))
const api = 'https://api.github.com/repos/'+repo+'/contents/mcp-room.json'

async function run(){
  const browser = await chromium.launch({executablePath:process.env.MCP_CHROMIUM})
  try {
    const context = await browser.newContext({locale:'zh-CN'})
    // Exercise the copy handler without modifying the desktop clipboard.
    await context.addInitScript(() => {
      let copied = ''
      Object.defineProperty(navigator, 'clipboard', {value: {
        writeText: async value => { copied = value },
        readText: async () => copied
      }})
    })
    const requests = [], errors = []
    await context.route('**/*', async route => {
      const url = route.request().url()
      if(url === api) {
        assert.equal(route.request().method(), 'GET')
        assert.equal(route.request().headers().authorization, undefined)
        const content = Buffer.from(JSON.stringify(packet)).toString('base64')
        return route.fulfill({json:{type:'file',encoding:'base64',content},headers:{'access-control-allow-origin':'*'}})
      }
      if ([base,...['style.css','app.js','room.js','mascot.png'].map(x=>base+x)].includes(url)){
        return route.fulfill({path:path.resolve('web',url.slice(base.length)||'index.html')})
      }
      requests.push(url)
      return route.abort()
    })
    const page = await context.newPage()
    page.setDefaultTimeout(7000)
    page.on('pageerror',e=>errors.push(String(e)))
    await page.setViewportSize({width:1180,height:755})
    await page.goto(base)
    await page.fill('#repo',repo)
    await page.click('#choose button')
    await page.waitForSelector('#password')
    assert.equal(page.url(),base+'#'+repo)
    await page.screenshot({path:'dist/guest-desktop.png'})
    await page.fill('#password','001123')
    await page.click('#unlock button')
    await page.waitForSelector('#password')
    assert.equal(await page.textContent('#code'),'')
    await page.fill('#password',fixture)
    await page.click('#unlock button')
    await page.waitForSelector('#copy')
    assert.equal(await page.textContent('#code'),code)
    await page.click('#copy')
    assert.equal(await page.evaluate(()=>navigator.clipboard.readText()),code)
    await page.setViewportSize({width:375,height:812})
    await page.screenshot({path:'dist/guest-mobile.png',fullPage:true})
    await page.click('#en')
    assert.ok(await page.evaluate(()=>document.documentElement.scrollWidth<=innerWidth))
    await page.click('#hide')
    assert.equal(await page.textContent('#code'),'')
    assert.equal(await page.evaluate(()=>localStorage.length+sessionStorage.length),0)
    assert.deepEqual(errors,[])
    assert.deepEqual(requests,[])
    console.log('PASS Python → Chromium · wrong/correct password · simulated clipboard · mobile · English · lock · no external requests')
  } finally { await browser.close() }
}
run().catch(e=>{console.error(e);process.exitCode=1})
