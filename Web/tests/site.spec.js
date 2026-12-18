import { test, expect } from "@playwright/test"
import { readFileSync } from "node:fs"
const assets = "../GliderApp/GameAssets/"
test.beforeEach(async ({page}) => {
  page.on("pageerror",e => {throw e})
  await page.goto("./")
  await expect(page.locator("#preview > canvas")).toBeVisible({timeout:20000})
  await expect(page.locator("#play")).toBeEnabled()
  await expect(page.locator("#list button")).toHaveCount(32)
})
async function fits(page) {
  expect(await page.evaluate(()=>document.documentElement.scrollWidth <= innerWidth+1)).toBeTruthy()
}
async function select(page,name) {
  if (await page.isVisible("#houses")) await page.click("#houses")
  await page.fill("#search",name)
  await page.locator("#list").getByText(name,{exact:true}).first().click()
  await expect(page.locator("#title")).toHaveText(name,{timeout:10000})
  await expect(page.locator("#detail")).toHaveAttribute("aria-busy","false")
}
async function fly(page) {
  if (await page.isVisible("#resume")) await page.click("#resume")
  else await page.click("#play")
  await expect(page.locator("#display canvas")).toBeVisible()
  const room = await page.locator("#display canvas").boundingBox()
  expect(room.width/room.height).toBeCloseTo(512/322,1)
  await page.keyboard.down("ArrowRight")
  await page.waitForTimeout(240)
  await page.keyboard.up("ArrowRight")
  await page.click("#pause")
  await expect(page.locator("dialog h2")).toHaveText("Paused")
}

test("Glider 4 title, reduced motion and returning from Houses",async ({page})=>{
  await page.emulateMedia({reducedMotion:"reduce"})
  await expect(page.locator("#mast")).toBeInViewport({ratio:1})
  await expect.poll(()=>page.locator("#mast img").evaluateAll(images=>
    images.map(img=>[img.naturalWidth,img.naturalHeight]))).toEqual([[64,342],[512,342],[64,342]])
  await expect(page.locator("#sky .plane")).toHaveCSS("animation-name","none")
  await expect(page.locator("#tips>div:visible")).toHaveCount(1)
  await select(page,"Slumberland")
  await expect(page.locator("#mast")).toBeHidden()
  await page.click("#home")
  await expect(page.locator("#mast")).toBeVisible()
  await expect(page.locator("#title")).toHaveText("Slumberland")
  await fits(page)
  await page.click("#play")
  await expect(page.locator("#display canvas")).toBeVisible()
})

test("classic linked rooms, controls, pause and continue",async ({page},info)=>{
  await fits(page)
  await select(page,"The House")
  await expect(page.locator("#browse option")).toHaveCount(63)
  if (info.project.name!=="desktop") {
    await page.click("#play")
    const room = await page.locator("#display canvas").boundingBox()
    expect(room.width).toBeGreaterThan(300)
    await page.locator("#right button").nth(1).tap()
    await page.setViewportSize({width:844,height:390})
    await fits(page)
    const side = await page.locator("#left").boundingBox()
    expect(side.width).toBeGreaterThanOrEqual(44)
    await page.locator("#pause").tap()
    await page.getByRole("button",{name:"Houses",exact:true}).click()
  }
  await fly(page)
  await expect(page.locator("dialog small").first()).toContainText("Saved")
  await page.getByRole("button",{name:"Houses",exact:true}).click()
  await expect(page.locator("#search")).toBeInViewport()
  await page.click("#home")
  await expect(page.locator("#resume")).toBeInViewport({ratio:1})
  expect(await page.locator("#resume").evaluate(el=>el.scrollWidth<=el.clientWidth+1)).toBe(true)
  await page.reload()
  await expect(page.locator("#preview canvas")).toBeVisible()
  await select(page,"The House")
  await page.click("#resume")
  await expect(page.locator("#roomName")).toContainText("Welcome")
  await expect(page.locator("#roomNumber")).toHaveAccessibleName("Room 1")
  await expect(page.locator("#houseName")).toHaveText("The House")
  await expect(page.locator("#score")).toHaveAccessibleName("Score 0")
  await expect(page.locator("#counters .energy")).toHaveAccessibleName("Energy 0")
  await expect(page.locator("#counters>span:visible")).toHaveCount(3)
})
test("keys swap, persist and reset without triggering play under a dialog",async ({page})=>{
  const control = name=>page.getByRole("button",{name,exact:true})
  await page.click("#help")
  await control("Keyboard").click()
  await control("Move left alternate: A").click()
  await page.keyboard.press("d")
  await expect(control("Move right alternate: A")).toBeVisible()
  await control("Fire alternate: —").click()
  await page.keyboard.press("Escape")
  await expect(control("Fire alternate: —")).toBeVisible()
  await control("Pause primary: P").click()
  await page.keyboard.press("k")
  await control("Done").click()
  await control("Done").click()
  await page.reload()
  await page.click("#play")
  await page.keyboard.press("p")
  await expect(page.locator("dialog")).toBeHidden()
  await page.keyboard.press("k")
  await control("Keyboard").click()
  await control("Move right alternate: A").click()
  await page.keyboard.press("Backspace")
  await expect(control("Move right alternate: —")).toBeVisible()
  await control("Reset keys").click()
  await expect(control("Pause primary: P")).toBeVisible()
  await control("Done").click()
  await control("Resume").click()
  await page.keyboard.press("p")
  await expect(page.locator("dialog h2")).toHaveText("Paused")
})

test("public links, offline scores and private browser history",async ({page})=>{
  await expect(page.locator("footer")).toContainText("Adapted for the web by Austin McChord")
  for (const path of ["amcchord/glider-mac","softdorothy/Glider4","softdorothy/GliderPRO"]) {
    await expect(page.locator('footer a[href="https://github.com/'+path+'"]')).toBeVisible()
  }
  await page.route("**/scores.php?*",route=>route.abort())
  await page.click("#scores")
  await expect(page.getByLabel("High scores for")).toHaveValue("classic-the-house")
  await expect(page.getByText("Global scores are unavailable.")).toBeVisible()
  await page.getByRole("button",{name:"This browser"}).click()
  await expect(page.locator(".boardList")).toContainText("No scores")
  await page.getByRole("button",{name:"Done"}).click()
  await fly(page)
  await page.getByRole("dialog").getByText("High scores",{exact:true}).click()
  await page.getByRole("button",{name:"Back"}).click()
  await expect(page.locator("dialog h2")).toHaveText("Paused")
})

test("flight pads block text selection and release each finger independently",async ({page},info)=>{
  if (info.project.name==="desktop") {
    const client=await page.context().newCDPSession(page)
    await client.send("Emulation.setTouchEmulationEnabled",{enabled:true})
  }
  await page.locator("#play").click()
  const right=page.locator("#right button").nth(1)
  const energy=page.locator("#left button").last()
  await expect(right).toBeVisible()
  const protection=await page.locator(".pad button,.pad canvas").evaluateAll(nodes=>nodes.every(el=>{
    const css=getComputedStyle(el)
    if ((css.webkitUserSelect || css.userSelect)!=="none") return false
    if (el.tagName==="CANVAS" && css.pointerEvents!=="none") return false
    return ["selectstart","contextmenu","dragstart"].every(type=>
      !el.dispatchEvent(new Event(type,{bubbles:true,cancelable:true})))
  }))
  expect(protection).toBe(true)

  // WebKit doesn't expose a Touch constructor. Model the browser's contact
  // lists, including a release retargeted outside the original button.
  const states=await page.evaluate(()=>{
    const steer=document.querySelector("#right button:nth-child(2)")
    const boost=document.querySelector("#left button:last-child")
    const log=[]
    function send(target,type,changed,active) {
      const contacts=ids=>ids.map(identifier=>({identifier,target}))
      const e=Object.assign(new Event(type,{bubbles:true,cancelable:true}),{
        changedTouches:contacts(changed),touches:contacts(active)
      })
      target.dispatchEvent(e)
      if (type==="touchstart" && !e.defaultPrevented) throw Error("Unprotected hold")
      log.push([steer,boost].map(pad=>pad.classList.contains("down")))
    }
    send(steer,"touchstart",[1],[1])
    send(boost,"touchstart",[2],[1,2])
    send(steer,"touchstart",[3],[1,2,3])
    send(document,"touchend",[1],[2,3])
    send(document,"touchcancel",[2],[3])
    send(document,"touchend",[3],[])
    // Missing final release: on the next contact, only that pad is down.
    send(steer,"touchstart",[4],[4])
    send(boost,"touchstart",[5],[5])
    return log
  })
  expect(states).toEqual([[true,false],[true,true],[true,true],[true,true],
    [true,false],[false,false],[true,false],[false,true]])
  await page.locator("#pause").click()
  await expect(page.locator(".pad .down")).toHaveCount(0)
  await page.getByRole("button",{name:"Resume",exact:true}).click()
  await expect(energy).toBeVisible()
  await expect(page.locator(".pad .down")).toHaveCount(0)
})

test("thumb holds survive drift and stop on release or cancellation",async ({page},info)=>{
  await page.setViewportSize({width:844,height:390})
  const steer=page.locator("#right button").nth(1)
  const energy=page.locator("#left button").last()
  const down=page.locator(".pad .down")
  if (info.project.name!=="desktop") {
    await page.locator("#play").tap()
    // Observe a real WebKit touch before the tap helper lifts the finger.
    await page.evaluate(()=>{
      window.holds=[]
      window.addEventListener("touchstart",e=>{
        window.holds.push([e.defaultPrevented,document.querySelectorAll(".pad .down").length])
      })
    })
    for (const pad of await page.locator(".pad button").all()) {
      await pad.tap()
      await expect(down).toHaveCount(0)
    }
    expect(await page.evaluate(()=>window.holds)).toEqual(Array(6).fill([true,1]))
    await page.locator("#display canvas").tap()
    await expect(page.locator("dialog h2")).toHaveText("Paused")
    return
  }
  const client=await page.context().newCDPSession(page)
  await client.send("Emulation.setTouchEmulationEnabled",{enabled:true})
  await page.click("#play")
  const center=async (pad,id)=>{
    const {x,y,width,height}=await pad.boundingBox()
    return {x:x+width/2,y:y+height/2,id}
  }
  const right=await center(steer,1),left=await center(energy,2)
  const room=await center(page.locator("#display"),1)
  const fingers=(type,...touchPoints)=>client.send("Input.dispatchTouchEvent",{type,touchPoints})
  await fingers("touchStart",right)
  await fingers("touchStart",right,left)
  await fingers("touchMove",room,left)
  await expect(steer).toHaveClass(/down/)
  await expect(energy).toHaveClass(/down/)
  await fingers("touchEnd")
  await expect(down).toHaveCount(0)
  await expect(page.locator("dialog")).toBeHidden()
  await fingers("touchStart",right,left)
  await expect(down).toHaveCount(2)
  await fingers("touchCancel")
  await expect(down).toHaveCount(0)

  // Mouse/trackpad pointer capture must still work on a hybrid device.
  await page.mouse.move(right.x,right.y)
  await page.mouse.down()
  await page.mouse.move(room.x,room.y)
  await expect(steer).toHaveClass(/down/)
  await page.mouse.up()
  await expect(down).toHaveCount(0)
})

test("short touch landscapes use the full height between the controls",async ({page},info)=>{
  test.skip(info.project.name==="desktop")
  await page.click("#play")
  for (const [width,height] of [[750,318],[844,390],[678,288],[930,430]]) {
    await page.setViewportSize({width,height})
    const room=await page.locator("#display canvas").boundingBox()
    expect(room.height).toBeGreaterThan(height-1)
    expect(room.width/room.height).toBeCloseTo(512/322,2)
    for (const pad of await page.locator(".pad button,#pause").all()) {
      const box=await pad.boundingBox()
      expect(box.width).toBeGreaterThanOrEqual(44)
      expect(box.height).toBeGreaterThanOrEqual(44)
      expect(box.x+box.width<=room.x+1 || box.x>=room.x+room.width-1).toBeTruthy()
    }
  }
  // Safari reserves space on both sides of the landscape viewport.
  await page.setViewportSize({width:874,height:339})
  await page.addStyleTag({content:"body.flight{padding-inline:62px;padding-bottom:21px} #flight{height:318px}"})
  const hud=await page.locator("#hud").boundingBox()
  expect(hud.x).toBe(62)
  expect(hud.width).toBe(750)
  await page.locator("#display canvas").tap()
  await expect(page.getByRole("button",{name:"Resume"})).toBeInViewport({ratio:1})
  await expect(page.locator("dialog h2")).toBeInViewport({ratio:1})
})

test("scoreboard fits long names, large scores and all PRO supplies",async ({page})=>{
  await select(page,"Slumberland")
  await page.click("#play")
  await page.click("#pause")
  // Stress the widest combination without changing a checkpoint.
  await page.evaluate(()=>{
    const set = (selector,text)=>document.querySelector(selector).textContent = text
    set("#roomName","Under the attic stairs and round the corner")
    set("#roomNumber","379")
    set("#points","123456789")
    document.querySelector("#points").dataset.zeros = ""
    document.querySelector("#counters .foil").hidden = false
    document.querySelector("#counters .energy").classList.add("helium")
    set("#counters .energy .caption","Helium")
    for (const [key,value] of Object.entries({lives:99,energy:999,bands:999,foil:99,stars:999}))
      set("#counters ."+key+" b",value)
  })
  await expect(page.locator("#counters .sprite:visible")).toHaveCount(5)
  for (const [width,height] of [[1568,952],[1250,620],[1040,768],[844,390],[750,318],[740,375],[739,375],[680,375],[390,844],[320,568]]) {
    await page.setViewportSize({width,height})
    const problems = await page.locator("#hud").evaluate(hud=>{
      const issues = []
      const elements = hud.querySelectorAll("#location,#score,#counters>span,#pause")
      const bounds = hud.getBoundingClientRect()
      const boxes = []
      for (const el of elements) {
        const box = el.getBoundingClientRect()
        const label = el.id || el.className
        if (box.left<bounds.left || box.right>bounds.right || box.bottom>bounds.bottom ||
            box.top<bounds.top || el.scrollWidth>el.clientWidth+1) issues.push(label+" clipped")
        if (boxes.some(b=>box.left<b.right && box.right>b.left && box.top<b.bottom && box.bottom>b.top))
          issues.push(label+" overlaps")
        if (el.id==="pause" && (box.width<44 || box.height<44 || box.width>120)) issues.push("Pause size")
        boxes.push(box)
      }
      return issues
    })
    expect(problems,"width "+width).toEqual([])
  }
})
test("saved title fits wide, short windows after reload and resize",async ({page})=>{
  await fly(page)
  await expect(page.locator("dialog small").first()).toContainText("Saved")
  await page.setViewportSize({width:1834,height:552})
  await page.reload()
  await expect(page.locator("#resume")).toBeVisible()
  const title = page.locator("#title")
  await expect(title).toHaveText("The House")
  for (const [width,height] of [[1834,552],[1280,600],[940,530],[1024,768]]) {
    await page.setViewportSize({width,height})
    await fits(page)
    expect(await title.evaluate(el=>el.getBoundingClientRect().height /
      parseFloat(getComputedStyle(el).lineHeight))).toBeCloseTo(1,1)
    for (const id of ["title","resume","play","commands"])
      await expect(page.locator("#"+id)).toBeInViewport({ratio:1})
  }
})

test("create, drag, undo, add a room, test, download and reopen",async ({page})=>{
  await page.click("#houses")
  await page.click("#create")
  await page.getByLabel("House name").fill("Test house")
  await page.getByLabel("Add starter vents").uncheck()
  await page.click("#modal button.primary")
  await page.locator(".palette button").first().click()
  await fits(page)
  await expect(page.locator("#details")).toContainText("2/24")
  const box = await page.locator(".selected").boundingBox()
  const x=box.x+box.width/2,y=box.y+box.height/2
  await page.mouse.move(x,y)
  await page.mouse.down()
  await page.mouse.move(x+48,y+20)
  await page.mouse.up()
  expect((await page.locator(".selected").boundingBox()).x).toBeGreaterThan(box.x+40)
  await page.click("#undo")
  await page.click("#redo")
  await page.getByText("+ Room",{exact:true}).click()
  await page.click("#modal button.primary")
  await page.locator("#panel").getByLabel("Room name").fill("East wing")
  await page.locator("#panel").getByLabel("Room name").press("Enter")
  await expect(page.locator("#rooms option").last()).toContainText("East wing")
  await page.click("#test")
  await expect(page.locator("#roomName")).toContainText("East wing")
  await expect(page.locator("#roomNumber")).toHaveAccessibleName("Room 2")
  await page.click("#pause")
  await page.getByRole("button",{name:"Editor",exact:true}).click()
  const download = page.waitForEvent("download")
  await page.click("#download")
  const file = await download
  await expect(page.locator("#saved")).toContainText("Saved")
  await page.click("#exit")
  await page.reload()
  await select(page,"Test house")
  await expect(page.locator("#browse option").last()).toContainText("East wing")
  await page.setInputFiles("#files",{name:"Reopened.house",mimeType:"application/octet-stream",buffer:readFileSync(await file.path())})
  await expect(page.locator("#title")).toHaveText("Reopened")
  await expect(page.locator("#browse option").last()).toContainText("East wing")
})
test("invalid file leaves the library playable; drop PRO data fork",async ({page})=>{
  await page.setInputFiles("#files",{name:"broken.house",mimeType:"application/octet-stream",buffer:Buffer.from([0,1,2])})
  await expect(page.locator("#notice")).toBeVisible()
  await expect(page.locator("#title")).toHaveText("The House")
  const bytes = readFileSync(assets+"Houses/Sampler.glider-house/house.dat")
  const drag = await page.evaluateHandle(data=>{
    const transfer=new DataTransfer()
    transfer.items.add(new File([Uint8Array.from(data)],"Dropped.house"))
    return transfer
  },[...bytes])
  await page.dispatchEvent("body","drop",{dataTransfer:drag})
  await expect(page.locator("#title")).toHaveText("Dropped")
  await fly(page)
})

test("build a connected room, find a prize and undo the join",async ({page})=>{
  await page.click("#houses")
  await page.click("#create")
  await page.click("#modal button.primary")
  await expect(page.locator(".palette button").first()).toBeVisible()
  const compact=await page.isVisible("#showMap")
  if (!compact) await expect(page.locator("#mapStrip .roomTile canvas")).toBeVisible()
  await expect(page.locator("#undo")).toBeDisabled()
  await expect(page.locator("#details")).toContainText("3/24")
  const plane=await page.locator("#overlay .start").boundingBox()
  const x=plane.x+plane.width/2, y=plane.y+plane.height/2
  await page.mouse.move(x,y)
  await page.mouse.down()
  await page.mouse.move(x+plane.width,y)
  await page.mouse.up()
  // A pointer can land between game pixels at fractional display scales.
  expect(Math.abs(Number(await page.getByLabel("Start X").inputValue())-112)).toBeLessThanOrEqual(1)
  await page.click("#undo")
  await expect(page.getByLabel("Start X")).toHaveValue("64")
  await page.getByRole("button",{name:"Room",exact:true}).click()
  await expect(page.getByLabel("Right",{exact:true})).toBeChecked()
  await page.getByLabel("Right",{exact:true}).uncheck()
  if (compact) await page.tap("#showMap")
  await page.getByTitle("Add room right").filter({visible:true}).click()
  await page.locator("#modal").getByLabel("Room name").fill("Kitchen")
  await page.getByLabel("Suite",{exact:true}).fill("0")
  await expect(page.locator("#modal button.primary")).toBeDisabled()
  await page.getByLabel("Suite",{exact:true}).fill("1")
  await expect(page.getByLabel("Open the adjoining walls")).toBeChecked()
  await page.locator("#modal button.primary").click()
  await expect(page.getByLabel("Left",{exact:true})).toBeChecked()
  await expect(page.locator("#mapStrip [aria-current=true]")).toContainText("Kitchen")
  await expect(page.locator("#mapStrip .joined")).toHaveCount(2)
  await page.click("#undo")
  await expect(page.locator("#mapStrip .roomTile")).toHaveCount(1)
  await expect(page.getByLabel("Right",{exact:true})).not.toBeChecked()
  await page.click("#redo")
  await page.getByRole("button",{name:"Add",exact:true}).click()
  await page.getByLabel("Find object").fill("star")
  await expect(page.locator(".palette button canvas")).toBeVisible()
  const star=page.getByRole("button",{name:"Star",exact:true})
  if (await page.evaluate(()=>matchMedia("(pointer:fine)").matches)) {
    await star.dragTo(page.locator("#overlay"),{targetPosition:{x:148,y:132}})
    expect(Number(await page.getByLabel("X",{exact:true}).inputValue())).toBeLessThan(180)
  } else {
    await star.tap()
    await expect(page.locator("#placing")).toContainText("Star")
    await page.locator("#overlay").tap({position:{x:100,y:100}})
  }
  await expect(page.locator("#details")).toContainText("4/24")
  if (compact) await page.tap("#showMap")
  await page.locator(".mapViewport:visible [data-room='0']").click()
  await expect(page.locator("#rooms select")).toHaveValue("0")
  await expect(page.locator("#details")).toContainText("3/24")
  await fits(page)
})

test("map overview, zoom and search navigate large houses without an edit",async ({page})=>{
  await select(page,"Slumberland")
  await page.click("#edit")
  await page.locator("#showMap:visible, [title='Expand map']:visible").click()
  const map=page.locator(".fullMap")
  await expect(map.locator('[aria-current=true] canvas')).toBeVisible()
  await map.getByTitle("Zoom out").click()
  await map.getByTitle("Fit house").click()
  await expect(map.locator(".roomTile")).toHaveCount(383)
  expect(await map.locator(".overview").evaluate(el=>
    el.scrollHeight<=el.clientHeight+1 && el.scrollWidth<=el.clientWidth+1)).toBe(true)
  await map.locator("[data-room='1']").click()
  await expect(page.locator("#rooms select")).toHaveValue("1")
  await page.locator("#showMap:visible, [title='Expand map']:visible").click()
  await page.getByLabel("Find room").fill("Welcome")
  await page.getByLabel("Find room").press("Enter")
  await expect(page.locator("#rooms option:checked")).toContainText("Welcome")
  await expect(page.locator("#undo")).toBeDisabled()
})

test("Glider 4 creates native rooms, saves a draft and reopens the download",async ({page})=>{
  await page.click("#houses")
  await page.click("#create")
  await page.getByLabel("Glider 4",{exact:true}).check()
  await page.getByLabel("House name").fill("Oak Tree")
  await page.click("#modal button.primary")
  await expect(page.locator("#details")).toContainText("2/16")
  await expect(page.locator("#overlay .start")).toHaveCount(0)
  await page.getByText("+ Room",{exact:true}).click()
  await page.locator("#modal").getByLabel("Room name").fill("Attic")
  await page.click("#modal button.primary")
  await expect(page.getByLabel("Left",{exact:true})).toBeChecked()
  await expect(page.getByLabel("Right",{exact:true})).toBeChecked()
  await page.getByLabel("Room starts").selectOption("2")
  await page.getByRole("button",{name:"Add",exact:true}).click()
  await page.getByLabel("Find object").fill("Light switch")
  await page.locator(".palette button").click()
  await expect(page.locator("#details")).toContainText("3/16")
  await expect(page.locator("#saved")).toContainText("Saved")
  await page.reload()
  await select(page,"Oak Tree")
  await expect(page.locator("#era")).toContainText("Glider 4")
  await page.click("#edit")
  const download=page.waitForEvent("download")
  await page.click("#download")
  const file=await download
  expect(file.suggestedFilename()).toBe("Oak Tree.glider4")
  const buffer=readFileSync(await file.path())
  expect(buffer.length).toBe(13830)
  expect(buffer.readInt16BE(2)).toBe(2)
  await page.click("#exit")
  await page.setInputFiles("#files",{name:"Oak Copy.glider4",mimeType:"application/octet-stream",buffer})
  await expect(page.locator("#title")).toHaveText("Oak Copy")
  await page.click("#edit")
  await page.click("#rooms button:nth-child(3)")
  await page.getByRole("button",{name:"Room",exact:true}).click()
  await expect(page.getByLabel("Room starts")).toHaveValue("2")
  await page.click("#test")
  await expect(page.locator("#roomName")).toContainText("Attic")
})

test("touch placement, cancellation, edge selection and fine movement",async ({page},info)=>{
  if (info.project.name==="desktop") {
    // Exercise real multi-event touch sequences, including OS cancellation.
    const client=await page.context().newCDPSession(page)
    await client.send("Emulation.setTouchEmulationEnabled",{enabled:true})
    await page.click("#houses")
    await page.click("#create")
    await page.click("#modal button.primary")
    const palette=page.locator(".palette .swatch").first()
    await palette.waitFor()
    const source=await palette.boundingBox()
    const board=await page.locator("#overlay").boundingBox()
    const x=board.x+board.width*0.45,y=board.y+board.height*0.5
    const finger=(type,...touchPoints)=>client.send("Input.dispatchTouchEvent",{type,touchPoints})
    await finger("touchStart",{x:source.x+30,y:source.y+20})
    await finger("touchMove",{x,y})
    await expect(page.locator(".lens")).toBeVisible()
    await finger("touchEnd")
    const selection=page.locator(".mark.selected")
    const original=await selection.boundingBox()
    expect(Math.abs(original.x+original.width/2-x)).toBeLessThan(2)
    const xField=page.getByLabel("X",{exact:true})
    const initialX=await xField.inputValue()
    await finger("touchStart",{x,y})
    await finger("touchMove",{x:x+80,y:y-70})
    await expect(page.locator(".lens")).toBeVisible()
    await expect(xField).not.toHaveValue(initialX)
    await expect(page.locator(".lens")).toContainText("X "+await xField.inputValue())
    await finger("touchCancel")
    await expect(xField).toHaveValue(initialX)
    await expect(page.locator(".lens")).toHaveCount(0)
    expect(await selection.boundingBox()).toEqual(original)
    await page.click("#undo")
    await expect(page.locator("#details")).toContainText("3/24")
    return
  }
  await page.tap("#houses")
  await page.tap("#create")
  await page.getByLabel("Glider 4",{exact:true}).check()
  await page.tap("#modal button.primary")
  const board=page.locator("#overlay")
  const candle=page.getByRole("button",{name:"Candle",exact:true})
  await candle.tap()
  await page.tap("#placing button")
  await expect(page.locator("#undo")).toBeDisabled()
  await candle.tap()
  await board.tap({position:{x:3,y:70}})
  const x=page.getByLabel("X",{exact:true})
  await expect(x).toHaveValue("0")
  await page.getByTitle("Move right one pixel").tap()
  await expect(x).toHaveValue("1")
  await page.tap("#undo")
  await expect(x).toHaveValue("0")
  const b=await board.boundingBox()
  await board.tap({position:{x:b.width*136/512,y:b.height-16}})
  await expect(page.getByLabel("Y",{exact:true})).toBeDisabled()
  for (const [width,height] of [[320,568],[568,320],[390,844],[844,390],[744,1133],[1024,768],[1194,834]]) {
    await page.setViewportSize({width,height})
    await fits(page)
    // WebKit rounds the clipping rectangle to whole pixels at fractional zoom.
    for (const target of [board,page.locator("#tabs")]) {
      await expect(target).toBeInViewport({ratio:.99})
      const rect=await target.boundingBox()
      expect(rect.y).toBeGreaterThanOrEqual(0)
      expect(rect.y+rect.height).toBeLessThanOrEqual(height)
    }
  }
})

test("classic editor archive restores room data and art",async ({page})=>{
  await select(page,"The House")
  await page.click("#edit")
  await expect(page.locator("#saved")).toContainText("Saved")
  const download=page.waitForEvent("download")
  await page.click("#download")
  const file=await download
  expect(file.suggestedFilename()).toMatch(/\.zip$/)
  await page.click("#exit")
  await select(page,"Slumberland")
  await page.setInputFiles("#files",{name:"Classic.zip",mimeType:"application/zip",buffer:readFileSync(await file.path())})
  await expect(page.locator("#title")).toHaveText("The House copy")
  await expect(page.locator("#browse option")).toHaveCount(63)
  await fly(page)
})
test("every hosted house renders and starts",async ({page},info)=>{
  test.skip(info.project.name !== "desktop")
  test.setTimeout(150000)
  const catalog=await (await page.request.get("houses.json")).json()
  for (const h of catalog) {
    await select(page,h.name)
    await expect(page.locator("#browse option"),h.name).toHaveCount(h.rooms)
    await page.click("#play")
    await expect(page.locator("#display canvas"),h.name).toBeVisible()
    await page.waitForTimeout(80)
    await page.click("#pause")
    await page.getByRole("button",{name:"Houses",exact:true}).click()
  }
})

test("link a switch, preserve the original and filter the local library",async ({page})=>{
  await page.click("#houses")
  await page.click("#create")
  await page.click("#modal button.primary")
  await page.locator("#panel select").selectOption({label:"Switches"})
  await page.getByRole("button",{name:"Light Switch",exact:true}).click()
  const target = page.getByLabel("Target object")
  await target.selectOption("0")
  await expect(target).toHaveValue("0")
  await page.getByText("Unlink",{exact:true}).click()
  await expect(target).toHaveValue("")
  await expect(page.locator("#saved")).toContainText("Saved")
  await page.click("#exit")
  await page.getByRole("button",{name:"Local",exact:true}).click()
  await expect(page.locator("#list button")).toHaveCount(1)
  await page.getByRole("button",{name:"Glider 4",exact:true}).click()
  await expect(page.locator("#list button")).toHaveCount(11)
})
test("linked local files in either order never leave the browser",async ({page})=>{
  const requests=[]
  page.on("request",req=>{
    if (!req.url().startsWith("blob:")) requests.push([req.method(),req.url()])
  })
  await page.setInputFiles("#files",["The House 2","The House"].map(name=>assets+"Glider4/houses/"+name+".glider4"))
  await expect(page.locator("#private")).toBeVisible()
  await expect(page.locator("#title")).toHaveText("The House")
  await expect(page.locator("#browse option")).toHaveCount(63)
  await page.click("#scores")
  await expect(page.getByRole("button",{name:"Global top 25"})).toHaveCount(0)
  await page.getByRole("button",{name:"Done"}).click()
  await fly(page)
  const art = new URL("classic.zip",page.url()).href
  expect(requests.filter(([method,url])=>method!=="GET" || url!==art)).toEqual([])
})

test("The House opens by default; share a hosted house without private query data",async ({page})=>{
  await expect(page.locator("#title")).toHaveText("The House")
  await expect(page.locator("#era")).toContainText("Glider 4")
  await expect(page.locator("#browse option")).toHaveCount(63)
  await page.goto("./?house=slumberland&private=remove#old")
  await expect(page.locator("#title")).toHaveText("Slumberland")
  await page.evaluate(()=>Object.defineProperty(navigator,"clipboard",{value:{
    writeText:async text=>{window.copied=text}
  },configurable:true}))
  await page.click("#share")
  const link = await page.evaluate(()=>window.copied)
  expect(link).toBe(new URL("./?house=pro-slumberland",page.url()).href)
  await page.goto(link)
  await expect(page.locator("#browse option")).toHaveCount(383)
  await select(page,"The House")
  await expect(page).toHaveURL(/\?house=classic-the-house$/)
  await page.evaluate(()=>Object.defineProperty(navigator,"clipboard",{value:undefined}))
  await page.click("#share")
  await expect(page.locator("dialog input")).toHaveValue(page.url())
  await page.getByRole("button",{name:"Done"}).click()
  await page.click("#edit")
  await expect(page.locator("#saved")).toContainText("Saved")
  await page.click("#exit")
  expect(new URL(page.url()).searchParams.has("house")).toBe(false)
  await expect(page.locator("#share")).toBeHidden()
})

test("unknown link falls back to the playable classic; landscape controls fit",async ({page})=>{
  await page.setViewportSize({width:667,height:375})
  await page.goto("./?house=unknown")
  await expect(page.locator("#notice")).toContainText("not found")
  await expect(page.locator("#title")).toHaveText("The House")
  await fits(page)
  await expect(page.locator("#play")).toBeInViewport({ratio:1})
  await page.click("#play")
  await page.keyboard.press("p")
  await expect(page.getByRole("button",{name:"Resume"})).toBeFocused()
  await expect(page.locator("dialog")).toBeInViewport({ratio:1})
  await page.getByRole("button",{name:"Restart"}).click()
  await expect(page.locator("dialog h2")).toHaveText("Restart?")
  await page.keyboard.press("Escape")
  await expect(page.locator("dialog h2")).toHaveText("Paused")
  await page.keyboard.press("p")
  await expect(page.locator("dialog")).toBeHidden()
})

test("music starts on play and resumes in place; independent volume and mute survive reload",async ({page})=>{
  // Observe actual decoded buffers, playback offsets and the connected
  // Web Audio gain without substituting a mock player or fake clock.
  await page.addInitScript(()=>{
    const outputs = new WeakMap()
    const connect = AudioNode.prototype.connect
    AudioNode.prototype.connect = function(destination,...args) {
      outputs.set(this,destination)
      return connect.call(this,destination,...args)
    }
    const start = AudioBufferSourceNode.prototype.start
    window.sounds = []
    AudioBufferSourceNode.prototype.start = function(...args) {
      const output = outputs.get(this)
      const peak = this.buffer.getChannelData(0).reduce((a,b)=>Math.max(a,Math.abs(b)),0)
      window.sounds.push({seconds:this.buffer.duration,offset:args[1]||0,peak,level:output.gain.value})
      return start.apply(this,args)
    }
  })
  const ready = async () => {
    await page.reload()
    await expect(page.locator("#play")).toBeEnabled()
    expect(await page.evaluate(()=>window.sounds)).toEqual([])
  }
  const music = page.getByRole("slider",{name:"Music"})
  const effects = page.getByRole("slider",{name:"Sound effects"})
  const notes = () => page.evaluate(()=>window.sounds.filter(s=>s.seconds>2 && s.peak>0))
  await ready()
  await page.click("#play")
  await expect.poll(async ()=>(await notes()).length).toBeGreaterThan(0)
  expect((await notes())[0].level).toBeCloseTo(.55)
  await page.waitForTimeout(180)
  await page.click("#pause")
  await effects.fill("0")
  await music.fill("32")
  await page.evaluate(()=>{window.sounds=[]})
  await page.getByRole("button",{name:"Resume"}).click()
  await expect.poll(async ()=>(await notes()).some(s=>s.offset>0)).toBe(true)
  await ready()
  await page.click("#sound")
  await expect(effects).toHaveValue("0")
  await expect(music).toHaveValue("32")
  await page.getByRole("button",{name:"Done"}).click()
  await page.click("#play")
  await expect(page.locator("dialog h2")).toHaveText("Start a new game?")
  await page.getByRole("button",{name:"Cancel"}).click()
  await page.click("#resume")
  await expect.poll(async ()=>(await notes()).length).toBeGreaterThan(0)
  expect((await notes())[0].level).toBeCloseTo(.32)
  await page.click("#pause")
  await music.fill("0")
  await effects.fill("75")
  await ready()
  await page.click("#sound")
  await expect(music).toHaveValue("0")
  await expect(effects).toHaveValue("75")
  await effects.fill("65")
  await expect.poll(()=>page.evaluate(()=>window.sounds.some(s=>s.peak>0 && s.level>0))).toBe(true)
  await page.getByRole("button",{name:"Done"}).click()
  await page.click("#resume")
  await page.waitForTimeout(350)
  expect(await notes()).toEqual([])
})

test("search, keyboard navigation and focus after room changes",async ({page})=>{
  await page.click("#houses")
  await page.fill("#search","Slumber")
  await page.locator("#search").press("Enter")
  await expect(page.locator("#title")).toHaveText("Slumberland")
  await expect(page.locator("#play")).toBeFocused()
  await page.fill("#search","")
  await page.locator("#search").press("ArrowDown")
  await expect(page.locator("#list button").first()).toBeFocused()
  await page.keyboard.press("ArrowDown")
  await expect(page.locator("#list button").nth(1)).toBeFocused()
  await page.keyboard.press("Enter")
  await expect(page.locator("#title")).toHaveText("Combo House")
  const next = page.getByRole("button",{name:"Next room"})
  await next.focus()
  await page.keyboard.press("Enter")
  await expect(next).toBeFocused()
  await expect(page.locator("#browse option:checked")).toHaveText(/^2\./)
})

test("blocked storage still allows play and reports unsaved progress",async ({page})=>{
  await page.addInitScript(()=>{
    Object.defineProperty(window,"indexedDB",{get(){throw Error("Blocked")}})
    Object.defineProperty(window,"localStorage",{get(){throw Error("Blocked")}})
  })
  await page.reload()
  await page.click("#sound")
  await page.getByRole("slider",{name:"Music"}).fill("20")
  await page.getByRole("button",{name:"Done"}).click()
  await page.click("#play")
  await page.click("#pause")
  await expect(page.locator("dialog small")).toContainText("Not saved")
  await expect(page.getByRole("slider",{name:"Music"})).toHaveValue("20")
  await page.keyboard.press("Escape")
  await expect(page.locator("dialog")).toBeHidden()
})

test("a failed or slow download cannot replace a newer selection",async ({page})=>{
  await page.click("#houses")
  const path = "**/houses/pro-sampler.zip"
  await page.route(path,route=>route.fulfill({status:503,body:"Unavailable"}),{times:1})
  await page.fill("#search","Sampler")
  await page.locator("#list button").first().click()
  await expect(page.locator("#notice")).toContainText("Could not download")
  await expect(page.locator("#title")).toHaveText("The House")
  await expect(page.locator("#play")).toBeEnabled()
  let release
  const delayed = new Promise(resolve=>{release=resolve})
  await page.route(path,async route=>{await delayed;await route.continue()})
  const pending = page.waitForRequest(path)
  await page.locator("#list button").first().click()
  await pending
  await select(page,"Slumberland")
  const response = page.waitForResponse(path)
  release()
  await response
  await page.click("#play")
  await page.click("#pause")
  await expect(page.locator("dialog .where b")).toHaveText("Slumberland")
  await expect(page).toHaveURL(/house=pro-slumberland$/)
})
