// Refresh the shipped opening frames from a local build. No web requests
// leave the browser: only files from the packed game are served.
import { chromium } from "@playwright/test"
import { mkdirSync, readFileSync } from "node:fs"
import { fileURLToPath } from "node:url"

const site=fileURLToPath(new URL("../DerivedData/Web/site/",import.meta.url))
const output=fileURLToPath(new URL("art/previews/",import.meta.url))
const catalog=JSON.parse(readFileSync(site+"houses.json"))
// These houses begin in darkness. The library renders the same opening
// room with its lights on, so the card can show more than a black screen.
const dark=new Set(["pro-art-museum","classic-hands-off-house","classic-house-of-the-rising-sun"])
mkdirSync(output,{recursive:true})
const browser=await chromium.launch()
try {
  const page=await browser.newPage()
  const origin="http://127.0.0.1/"
  await page.route("**/*",route=>{
    const url=new URL(route.request().url())
    if (url.origin+"/"!==origin || url.pathname==="/scores.php") return route.abort()
    return route.fulfill({path:site+(url.pathname.slice(1)||"index.html")})
  })
  await page.clock.install({time:new Date("2026-01-01T12:00:00")})
  await page.clock.pauseAt(new Date("2026-01-01T12:01:00"))
  for (const house of catalog) {
    await page.goto(origin+"?house="+house.id)
    await page.waitForSelector("#preview canvas")
    const name=await page.locator("#title").textContent()
    if (name!==house.name) throw Error("Unexpected house: "+name)
    const opening=await page.locator("#browse select").evaluate(el=>el.selectedOptions[0].textContent)
    let canvas=page.locator("#preview canvas")
    if (!dark.has(house.id)) {
      await page.locator("#play").evaluate(el=>el.click())
      if (house.classic) await page.keyboard.down("ArrowRight")
      await page.clock.runFor(700)
      if (house.classic) await page.keyboard.up("ArrowRight")
      const room=await page.locator("#roomNumber").textContent()
      if (!opening.startsWith(room+". ")) throw Error("Left opening room: "+name)
      canvas=page.locator("#display canvas")
    }
    await canvas.evaluate(el=>{
      document.body.replaceChildren(el)
      el.style.cssText="display:block;width:1024px;height:644px;image-rendering:pixelated"
    })
    await page.locator("body > canvas").screenshot({path:output+house.id+".png"})
    console.log(name,opening)
  }
} finally { await browser.close() }
