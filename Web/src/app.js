import { $, button, close, field, modal, navigation, node, notify, row } from "./ui.js"
import { dropped, hosted, importFiles, prepare } from "./loader.js"
import { connect, load, persist } from "./storage.js"
import { start, leaderboard, help } from "./play.js"
import { editor } from "./editor.js"

let catalog = [], local = [], current, acquiring = 0, storage = false, filter = "All"
function mode(section) {
  document.body.className = section
  for (const id of ["library","workshop","flight"]) $(id).hidden = id !== section
  $("mast").hidden = section !== "library"
  document.querySelector("footer").hidden = $("mast").hidden
  window.scrollTo(0,0)
}
function list() {
  $("total").textContent = local.length + catalog.length
  const result = $("list")
  result.replaceChildren()
  for (const [name,items] of [["On this device",local],["Glider PRO",catalog.filter(h=>!h.classic)],["Glider 4",catalog.filter(h=>h.classic)]]) {
    if (filter==="Local" && items!==local) continue
    if (filter!=="All" && filter!=="Local" && !name.endsWith(filter)) continue
    const visible = items.filter(h => h.name.toLowerCase().includes($("search").value.trim().toLowerCase()))
    if (!visible.length) continue
    result.append(node("h3",name))
    for (const info of visible) {
      const item = button("",() => openHouse(info))
      item.append(node("span",info.name),node("small",info.rooms))
      item.setAttribute("aria-pressed",info.id === current?.info.id)
      result.append(item)
    }
  }
  if (!result.children.length) {
    let text = "No matching houses."
    if (filter==="Local" && !local.length) text="Open a file or create a house to save it here."
    result.append(node("p",text))
  }
}
function busy(value) {
  $("detail").setAttribute("aria-busy",value)
  for (const id of ["play","edit","scores","resume"]) $(id).disabled = value || !current
  $("loading").hidden = !value
}
function library() {
  mode("library")
  list()
  if (!current) return
  const {info,screen,view,run,progress} = current
  document.title = info.name + " · Glider"
  $("title").textContent = info.name
  let era = "PRO"
  if (info.classic) era = "Glider 4"
  let unit = " rooms"
  if (view.rooms.length === 1) unit = " room"
  $("era").textContent = era + " · " + view.rooms.length + unit
  $("preview").replaceChildren(screen)
  $("resume").hidden = !progress.save
  $("edit").textContent = "Edit copy"
  if (info.draft) $("edit").textContent = "Edit"
  navigation($("browse"),view,id => {
    try { current.view = run("room",{id}); library() }
    catch { notify("This room cannot be displayed.") }
  })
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
async function openHouse(info, incoming, make=false) {
  const ticket = ++acquiring
  busy(true)
  $("loading").textContent = "Opening " + info.name + "…"
  try {
    let house = incoming
    if (!house) {
      if (info.url) house = await hosted(info)
      else house = await load("files",info.id)
    }
    const session = await prepare(house)
    let progress = {}
    if (storage && !incoming) progress = await load("progress",info.id) || {}
    if (ticket !== acquiring) return
    info.rooms = session.view.rooms.length
    current = {...session,info,house,progress}
    if (incoming && !make) remember(info,house).catch(e=> notify(e.message))
    library()
    if (make) edit()
  } catch(error) { if (ticket === acquiring) failure(error) }
}
function launch(test=false,resume=false) {
  mode("flight")
  start(current,test,resume,() => {
    if (test) {
      mode("workshop")
      current.returnToEditor()
    } else library()
  })
}
function edit() {
  ++acquiring
  mode("workshop")
  editor(current,remember,library,() => launch(true))
}
function create() {
  const name = node("input","",{maxLength:60,value:"Untitled house"})
  const submit = () => {
    if (!name.value.trim()) return name.focus()
    close()
    const info = {id:crypto.randomUUID(),name:name.value.trim(),classic:false,draft:true}
    openHouse(info,{name:info.name,resources:{}},true)
  }
  name.onkeydown = e => { if (e.key==="Enter") submit() }
  modal("New house",field("House name",name),row(button("Cancel",close),button("Create",submit,"primary")))
  name.select()
}
async function importHouse(entries) {
  try {
    const house = await importFiles(await entries,catalog)
    await openHouse({id:crypto.randomUUID(),name:house.name,classic:house.classic},house)
  } catch(error) { failure(error) }
}

$("search").oninput = list
for (const option of $("filters").children) option.onclick = () => {
  filter = option.textContent
  for (const item of $("filters").children) item.setAttribute("aria-pressed",item===option)
  list()
  $("list").scrollTop=0
}
$("edit").onclick = edit
$("play").onclick = () => launch()
$("resume").onclick = () => launch(false,true)
$("scores").onclick = () => leaderboard(current)
$("help").onclick = help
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
  mode("library")
  busy(true)
  const saved = connect().then(items=> {local=items; storage=true}).catch(()=>notify("Browser storage unavailable. Download your edits."))
  catalog = await (await fetch("houses.json")).json()
  await saved
  list()
  if (!acquiring) await openHouse(catalog.find(h => h.name==="Slumberland") || catalog[0])
}
init().catch(failure)
