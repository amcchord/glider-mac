import { test, expect } from "@playwright/test"

test.use({javaScriptEnabled:false})

test("the static page exposes a fetchable share card before the game loads",async ({page,request})=>{
  await page.goto("./")
  const meta=selector=>page.locator("meta["+selector+"]").getAttribute("content")
  const title=await meta('property="og:title"')
  expect(title).toBe(await page.title())
  expect(title).toContain("Glider")
  expect(await meta('name="twitter:title"')).toBe(title)
  expect(await meta('name="twitter:card"')).toBe("summary_large_image")
  const image=await meta('property="og:image"')
  const base="https://mcchord.net/glider/"
  expect(await meta('property="og:url"')).toBe(base)
  expect(image).toBe(base+"glider-share.png")
  expect(await meta('name="twitter:image"')).toBe(image)
  expect(await meta('property="og:image:alt"')).toBeTruthy()

  // Check the artifacts on the server under test, not a previous live build.
  const icon=await page.locator('link[rel="apple-touch-icon"]').getAttribute("href")
  for (const [path,width,height] of [[image.slice(base.length),1200,630],[icon,180,180]]) {
    const response=await request.get(path)
    expect(response.ok()).toBe(true)
    expect(response.headers()["content-type"]).toContain("image/png")
    const png=await response.body()
    expect(png.readUInt32BE(16)).toBe(width)
    expect(png.readUInt32BE(20)).toBe(height)
  }
  expect(await meta('property="og:image:width"')).toBe("1200")
  expect(await meta('property="og:image:height"')).toBe("630")
})
