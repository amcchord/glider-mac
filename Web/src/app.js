import { $, button, close, field, modal, navigation, node, notify, row } from "./ui.js"
import { dropped, hosted, importFiles, prepare, warmup } from "./loader.js"
import { connect, load, persist } from "./storage.js"
import { start, help, soundSettings } from "./play.js"
import { leaderboard } from "./scores.js"
import { address, initialHouse, copyLink } from "./links.js"
import { sprite } from "./sprites.js"
import { titleScene } from "./title.js"
import { editor } from "./editor.js"

let catalog = [], local = [], current, acquiring = 0, storage = false, filter = "All"
function mode(section) {
  document.body.className = section
  for (const id of ["library","workshop","flight"]) $(id).hidden = id !== section
  document.querySelector("footer").hidden = section !== "library"
  window.scrollTo(0,0)
}
function chooseHouse(open) {
  $("library").classList.toggle("choosing",open)
  $("houses").setAttribute("aria-expanded",open)
  window.scrollTo(0,0)
  if (open) {
    list(true)
    if (matchMedia("(pointer:fine)").matches) $("search").focus({preventScroll:true})
  } else {
    primary().focus({preventScroll:true})
  }
}
function list(reveal=false) {
  const count = local.length + catalog.length
  let shown = 0
  const result = $("list")
  const scroll = result.scrollTop
  const focus = result.contains(document.activeElement)
  result.replaceChildren()
  for (const [name,items] of [["On this device",local],["Glider 4",catalog.filter(h=>h.classic)],["Glider PRO",catalog.filter(h=>!h.classic)]]) {
    if (filter==="Local" && items!==local) continue
    if (filter!=="All" && filter!=="Local" && !name.endsWith(filter)) continue
    const visible = items.filter(h => h.name.toLowerCase().includes($("search").value.trim().toLowerCase()))
    if (!visible.length) continue
    shown += visible.length
    const heading = node("h3",name)
    heading.append(node("span","Rooms"))
    result.append(heading)
    for (const info of visible) {
      const item = button("",() => {
        if (current?.info.id === info.id && !$("play").disabled) return showDetail()
        openHouse(info)
      })
      item.append(node("span",info.name),node("small",info.rooms))
      item.setAttribute("aria-pressed",info.id === current?.info.id)
      result.append(item)
    }
  }
  $("total").textContent = String(shown)
  if (shown!==count) $("total").textContent += " / "+count
  if (!shown) {
    let text = "No matching houses."
    if (filter==="Local" && !local.length) text="Open a file or create a house to save it here."
    result.append(node("p",text))
  }
  const selected = result.querySelector('[aria-pressed="true"]')
  result.scrollTop = scroll
  if (selected && reveal) {
    if (focus) selected.focus({preventScroll:true})
    const box = selected.getBoundingClientRect(), frame = result.getBoundingClientRect()
    if (box.y < frame.y + 32 || box.bottom > frame.bottom)
      result.scrollTop += box.y-frame.y-(frame.height-box.height)/2
  }
}
function showDetail() {
  if (matchMedia("(max-width:855px)").matches || document.activeElement===$("search")) {
    window.scrollTo(0,0)
    primary().focus({preventScroll:true})
  }
}
function primary() {
  if ($("resume").hidden) return $("play")
  return $("resume")
}
function busy(value) {
  $("detail").setAttribute("aria-busy",value)
  for (const id of ["play","edit","scores","resume","share"]) $(id).disabled = value || !current
  $("loading").hidden = !value
}
// At roughly half scale, a 1-pixel checkerboard in the original PICT
// produces strong moiré. Average each 2x2 block before previewing it.
// Keep this work out of the game loop and off high-density displays.
const thumbnail = node("canvas","",{width:256,height:161,ariaLabel:"Room"})
function preview() {
  if (!current || $("library").hidden) return
  let image = current.screen
  if ($("preview").clientWidth*devicePixelRatio < 345) {
    thumbnail.getContext("2d").drawImage(image,0,0,256,161)
    image = thumbnail
  }
  if (image!==$("preview").firstElementChild) $("preview").replaceChildren(image)
}
new ResizeObserver(preview).observe($("preview"))
function browse() {
  const {view,run} = current
  preview()
  navigation($("browse"),view,id => {
    try { current.view = run("room",{id}); browse() }
    catch { notify("This room cannot be displayed.") }
  })
}
function library() {
  mode("library")
  list(true)
  if (!current) return
  const {info,view,progress} = current
  document.title = info.name + " · Glider"
  $("title").textContent = info.name
  let era = "Glider PRO"
  if (info.classic) era = "Glider 4"
  let unit = "rooms"
  if (view.rooms.length === 1) unit = "room"
  $("era").textContent = era + " · " + view.rooms.length + "\u00a0" + unit
  $("share").hidden = !info.url
  $("private").hidden = !!info.url
  $("resume").hidden = !progress.save
  $("play").classList.toggle("primary",!progress.save)
  $("playLabel").textContent = "Play"
  if (progress.save) $("playLabel").textContent = "New game"
  $("preview").setAttribute("aria-label","Preview of "+info.name)
  $("edit").textContent = "Edit copy"
  if (info.draft) $("edit").textContent = "Edit"
  browse()
  busy(false)
}
function failure(error) {
  busy(false)
  console.error(error)
  let message = error.message
  if (error instanceof WebAssembly.RuntimeError) message = "Cannot open this room. Check the house file."
  notify(message)
  if (!current) {
    $("loading").hidden = false
    $("loading").textContent = "Choose a house or reload to retry."
  }
}
function remember(info,house) {
  local = [info,...local.filter(it => it.id !== info.id)]
  return persist(info,house)
}
async function openHouse(info, incoming, make=false, initial=false) {
  const ticket = ++acquiring
  busy(true)
  $("loading").textContent = "Opening " + info.name + "…"
  try {
    let house = incoming
    if (!house) {
      if (info.url) house = await hosted(info)
      else house = await load("files",info.id)
    }
    if (ticket!==acquiring) return
    const session = await prepare(house)
    let progress = {}
    if (storage && !incoming) progress = await load("progress",info.id) || {}
    if (ticket !== acquiring) return
    info.rooms = session.view.rooms.length
    current = {...session,info,house,progress,catalog}
    if (incoming && !make) remember(info,house).catch(e=> notify(e.message))
    if (!initial || new URL(location.href).searchParams.has("house")) address(info)
    library()
    if (!initial && !make) showDetail()
    if (make) edit()
  } catch(error) { if (ticket === acquiring) failure(error) }
}
function launch(test=false,resume=false) {
  mode("flight")
  start(current,test,resume,() => {
    if (test) {
      mode("workshop")
      current.returnToEditor()
    } else {
      $("library").classList.add("choosing")
      $("houses").setAttribute("aria-expanded","true")
      library()
    }
  })
}
function edit() {
  ++acquiring
  mode("workshop")
  editor(current,remember,library,() => launch(true))
  address(current.info)
}
function create() {
  const name = node("input","",{maxLength:60,value:"Untitled house"})
  const format = node("fieldset","",{className:"formats"})
  const pro = node("input","",{type:"radio",name:"format",checked:true})
  const classic = node("input","",{type:"radio",name:"format"})
  const hint = node("small","",{ariaLive:"polite"})
  format.append(node("legend","House format"),row(field("Glider PRO",pro),field("Glider 4",classic)))
  format.onchange = () => {
    hint.textContent = "Build on multiple floors with up to 24 objects per room."
    if (classic.checked) hint.textContent = "Up to 16 objects per room. The builder links files automatically after every 40 rooms."
  }
  format.onchange()
  const vents = node("input","",{type:"checkbox",checked:true})
  const submit = () => {
    if (!name.value.trim()) return name.focus()
    close()
    const info = {id:crypto.randomUUID(),name:name.value.trim(),classic:classic.checked,draft:true}
    openHouse(info,{name:info.name,resources:{},classic:info.classic,vents:vents.checked},true)
  }
  name.onkeydown = e => { if (e.key==="Enter") submit() }
  modal("New house",format,hint,field("House name",name),field("Add starter vents",vents),
    row(button("Cancel",close),button("Create",submit,"primary")))
  if (matchMedia("(pointer:fine)").matches) name.select()
}
async function importHouse(entries) {
  const ticket = ++acquiring
  busy(true)
  $("loading").textContent = "Reading house…"
  try {
    const house = await importFiles(await entries,catalog)
    if (ticket!==acquiring) return
    await openHouse({id:crypto.randomUUID(),name:house.name,classic:house.classic},house)
  } catch(error) { if (ticket===acquiring) failure(error) }
}

$("search").oninput = () => { list(); $("list").scrollTop=0 }
$("search").onkeydown = event => {
  if (event.isComposing) return
  if (event.key==="Enter") $("list").querySelector("button")?.click()
  if (event.key==="ArrowDown") $("list").querySelector("button")?.focus()
}
$("list").onkeydown = event => {
  const items = [...$("list").querySelectorAll("button")]
  const index = items.indexOf(event.target)
  if (index<0) return
  if (event.key==="ArrowDown" || event.key==="ArrowUp") {
    event.preventDefault()
    let next = index+1
    if (event.key==="ArrowUp") next = index-1
    items[next]?.focus()
  }
  if (event.key==="ArrowRight") primary().focus()
}
for (const option of $("filters").children) option.onclick = () => {
  filter = option.textContent
  for (const item of $("filters").children) item.setAttribute("aria-pressed",item===option)
  list()
  $("list").scrollTop=0
}
$("edit").onclick = edit
$("play").onclick = () => {
  if (!current.progress.save) return launch()
  modal("Start a new game?",node("p","Your next save will replace your progress in "+current.info.name+"."),
    row(button("Cancel",close),button("New game",()=>{close();launch()},"danger")))
}
$("resume").onclick = () => launch(false,true)
$("scores").onclick = () => leaderboard(current)
$("help").onclick = help
$("houses").onclick = () => chooseHouse(true)
$("home").onclick = () => chooseHouse(false)
document.addEventListener("keydown",event=>{
  if (event.defaultPrevented || event.repeat || event.isComposing ||
      $("library").hidden || document.querySelector("dialog").open ||
      event.altKey || event.metaKey || event.ctrlKey) return
  if ($("library").classList.contains("choosing")) {
    if (event.key==="Escape" && !(event.target===$("search") && $("search").value)) chooseHouse(false)
  } else if (event.target===document.body) {
    if (event.key==="Enter") primary().click()
    if (event.key==="ArrowDown") {
      event.preventDefault()
      chooseHouse(true)
    }
  }
})
$("share").onclick = () => copyLink(current.info)
$("sound").onclick = () => soundSettings(current?.audio)
$("create").onclick = create
$("import").onclick = () => $("files").click()
$("files").onchange = event => {
  const entries = Array.from(event.target.files,f=>[f.name,f])
  event.target.value=""
  if (entries.length) importHouse(entries)
}
window.ondragover = e => {
  e.preventDefault()
  if (!$("library").hidden) document.body.classList.add("drag")
}
window.ondragleave = e => {
  if (!e.relatedTarget) document.body.classList.remove("drag")
}
window.ondrop = e => {
  e.preventDefault()
  document.body.classList.remove("drag")
  if ($("library").hidden || document.querySelector("dialog").open) return notify("Return to Houses before importing.")
  importHouse(dropped(e.dataTransfer))
}
async function init() {
  titleScene()
  $("play").prepend(sprite("plane"))
  $("resume").prepend(sprite("plane"))
  mode("library")
  busy(true)
  warmup().catch(()=>{}) // prepare() reports the error with the house selection.
  const saved = connect().then(items=> {local=items; storage=true}).catch(()=>notify("Browser storage unavailable. Download your edits."))
  catalog = await (await fetch("houses.json")).json()
  const featured = id=>Number(id==="classic-the-house" || id==="pro-slumberland")
  catalog.sort((a,b) => featured(b.id)-featured(a.id) || a.name.localeCompare(b.name))
  await saved
  list()
  if (!acquiring) await openHouse(initialHouse(catalog),undefined,false,true)
}
init().catch(failure)
