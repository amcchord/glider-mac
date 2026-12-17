import { $, button, close, field, modal, navigation, node, notify, row, select } from "./ui.js"
import { archive } from "./files.js"

function numeric(name,value,change,min=0,max=512) {
  const input = node("input","",{type:"number",min,max,value})
  input.onchange = () => {
    if (!input.checkValidity() || !input.value) input.value=value
    else change(+input.value)
  }
  return field(name,input)
}
function string(name,value,maxLength,change) {
  const input=node("input","",{value,maxLength})
  input.onchange=()=>change(input.value)
  input.onkeydown=e=> { if (e.key==="Enter") input.blur() }
  return field(name,input)
}
function toggle(label,checked,change) {
  return field(label,node("input","",{type:"checkbox",checked,onchange:e=>change(e.target.checked)}))
}
function percent(value,extent) { return (value*100/extent)+"%" }
const backgrounds = ["Simple","Paneled","Basement","Child’s room","Asian","Unfinished","Swingers","Bathroom","Library","Garden","Skywalk","Dirt","Meadow","Field","Roof","Sky","Stratosphere","Stars"]
export function editor(session,remember,exit,test) {
  const {run,screen,resources} = session
  const catalog = run("catalog")
  const {info} = session
  const overlay = $("overlay"), panel = $("panel")
  let v = session.view, slot, drag, tab = "Add", group = catalog[0].group
  let air = false, dark = false, dirty = false, revision = 0

  if (!info.draft) {
    session.info = {id:crypto.randomUUID(),name:info.name+" copy",draft:true,classic:info.classic}
    session.progress = {}
  }
  const draft = session.info
  function snapshot() {
    const {data,sidecar} = run("export")
    draft.rooms = v.rooms.length
    session.house = {name:draft.name,parts:[data],sidecar,bounds:session.house.bounds,classic:v.classic,resources}
    return session.house
  }
  async function save() {
    const ticket = ++revision
    dirty = true
    $("saved").textContent = "Saving…"
    session.progress = {}
    try {
      await remember(draft,snapshot())
      if (ticket===revision) {
        dirty = false
        $("saved").textContent = "Saved in this browser"
      }
    } catch(error) {
      if (ticket===revision) $("saved").textContent = error.message
    }
  }
  function act(op,args={}) {
    try {
      v = run(op,args)
      if (v.message) notify(v.message)
      if (v.error) return
      session.view = v
      if (op==="room") slot = undefined
      else if (op!=="air" && op!=="dark") {
        slot = v.selected
        save()
      }
      if (op==="add" || op==="duplicate") tab="Object"
      render()
    } catch(error) { notify(error.message) }
  }
  function download() {
    const [name,data] = archive(snapshot())
    const link = node("a","",{download:name,href:URL.createObjectURL(new Blob([data],{type:"application/octet-stream"}))})
    document.body.append(link)
    link.click()
    link.remove()
    setTimeout(()=>URL.revokeObjectURL(link.href),60000)
  }
  function place(el,r,dx=0,dy=0) {
    Object.assign(el.style,{left:percent(r.left+dx,512),top:percent(r.top+dy,322),
      width:percent(r.right-r.left,512),height:percent(r.bottom-r.top,322)})
  }
  function highlight() {
    overlay.replaceChildren()
    for (const obj of v.objects) {
      if (!obj.rect) continue
      const badge = catalog.find(item=>item.id===obj.id)?.hidden
      if (!badge && obj.slot!==slot) continue
      const el = node("div",badge || "",{className:"mark"})
      if (obj.slot===slot) el.classList.add("selected")
      place(el,obj.rect)
      overlay.append(el)
    }
    if (v.room===v.first && !v.classic) {
      const start=node("span","➤",{className:"start",title:"Starting position"})
      start.style.left=percent(v.start.h,512)
      start.style.top=percent(v.start.v,322)
      overlay.append(start)
    }
  }
  function point(event) {
    const box = overlay.getBoundingClientRect()
    return {x:Math.round((event.clientX-box.left)*512/box.width),y:Math.round((event.clientY-box.top)*322/box.height)}
  }
  overlay.onpointerdown = event => {
    if (drag) return
    const {x,y} = point(event)
    const candidates = v.objects.filter(({rect:r})=>r && x>=r.left-4 && x<=r.right+4 && y>=r.top-4 && y<=r.bottom+4)
    const size = ({rect:r})=>(r.bottom-r.top)*(r.right-r.left)
    const obj = candidates.find(o=>o.slot===slot) || candidates.sort((a,b)=>size(a)-size(b))[0]
    slot = obj?.slot
    if (obj) {
      tab = "Object"
      drag = {id:event.pointerId,x,y,r:obj.rect,slot}
      overlay.setPointerCapture(event.pointerId)
    }
    render()
  }
  overlay.onpointermove = event => {
    if (event.pointerId!==drag?.id) return
    const {x,y} = point(event)
    place(overlay.querySelector(".selected"),drag.r,x-drag.x,y-drag.y)
  }
  overlay.onpointerup = event => {
    if (event.pointerId!==drag?.id) return
    const pos = point(event)
    const x = pos.x-drag.x, y = pos.y-drag.y, id=drag.slot
    drag = null
    if (Math.abs(x)+Math.abs(y)>2) act("move",{id,x,y})
    else highlight()
  }
  overlay.onlostpointercapture = () => { drag=null; highlight() }
  function palette() {
    const groups = [...new Set(catalog.map(item=>item.group))]
    panel.append(select("Object category",groups.map(g=>[g,g]),group,g=>{group=g;render()}))
    panel.append(node("small","Add an object, then drag it into place."))
    const grid = node("div","",{className:"palette"})
    for (const item of catalog.filter(item=>item.group===group))
      grid.append(button(item.name,()=>act("add",{id:item.id})))
    panel.append(grid)
  }

  function inspect() {
    const objects = v.objects.map(o=>[o.slot,(o.slot+1)+". "+o.name])
    panel.append(select("Object",[["","Select an object"],...objects],slot ?? "",id=>{
      slot = undefined
      if (id!=="") slot=+id
      render()
    }))
    const o = v.objects.find(o=>o.slot===slot)
    if (!o) return
    const id = slot
    const bytes = new Uint8Array(o.bytes)
    const data = new DataView(bytes.buffer)
    const kind = Object.keys(o.data)[0]
    const change = () => act("object",{id,bytes:[...bytes]})
    const short = (name,i,min=0,max=1024) => numeric(name,data.getInt16(i),n=>{data.setInt16(i,n);change()},min,max)
    const byte = (name,i) => numeric(name,bytes[i],n=>{bytes[i]=n;change()},0,255)
    const powered = (i,j) => toggle("Starts on",!!bytes[i],v=>{bytes[i]=bytes[j]=Number(v);change()})
    if (o.rect) {
      const {left,top} = o.rect
      panel.append(row(numeric("X",left,n=>act("move",{id,x:n-left}),-512),
                       numeric("Y",top,n=>act("move",{id,y:n-top}),-322,322)))
    }
    switch (kind) {
      case "blower": panel.append(short("Distance",6,-1024),powered(8,9)); break
      case "bonus": panel.append(row(short("Length",6),short("Points",8,0,32767)),powered(11,10)); break
      case "light": panel.append(short("Length",6),powered(10,11)); break
      case "appliance": panel.append(row(short("Height",6),byte("Delay",9)),powered(10,11)); break
      case "enemy": panel.append(row(short("Length",6),byte("Delay",8)),powered(10,11)); break
      case "switchObj": panel.append(short("Delay",6)); break
      case "transport": panel.append(row(short("Height",6),byte("Width",11))); break
      case "clutter": case "furniture":
        panel.append(row(short("Right",8,data.getInt16(4)+1),short("Bottom",6,data.getInt16(2)+1)))
        if (data.getInt16(10)>0) panel.append(short("Picture",10,0,32767))
    }
    if (o.links) {
      const choices=node("div","")
      const targets = room => {
        const valid = run("targets",{id,x:room})
        const options = valid.map(t=>[t.slot,(t.slot+1)+". "+t.name])
        let chosen = ""
        if (room===o.room && valid.some(t=>t.slot===o.target)) chosen=o.target
        let hint = "Select destination"
        if (!valid.length) hint="No compatible objects"
        choices.replaceChildren(select("Target object",[["",hint],...options],chosen,n=>{
          if (n!=="") act("link",{id,x:room,y:+n})
        }))
      }
      let first = v.room
      if (v.rooms.some(r=>r.id===o.room)) first = o.room
      panel.append(field("Link to room",select("Target room",v.rooms.map((r,i)=>[r.id,(i+1)+". "+r.name]),first,n=>targets(+n))),choices)
      targets(first)
      if (o.target!==255) panel.append(button("Unlink",()=>act("link",{id,x:-1})))
    }
    panel.append(row(button("Duplicate",()=>act("duplicate",{id})),button("Delete",()=>act("delete",{id}),"danger")))
  }

  function newRoom() {
    const current = v.rooms.find(r=>r.id===v.room)
    let x=current.suite+1,y=current.floor
    while (v.rooms.some(r=>r.suite===x && r.floor===y)) x++
    if (x>127) { x=current.suite; y++ }
    modal("Add room",
      row(numeric("Floor",y,n=>y=n,-8,55),numeric("Suite",x,n=>x=n,0,127)),
      node("p","Suites increase to the right. Floors increase upward. Open both adjoining walls to connect rooms."),
      row(button("Cancel",close),button("Add room",()=>{close();tab="Room";act("room+",{x,y})},"primary")))
  }
  function room() {
    const r=v.rooms.find(r=>r.id===v.room)
    const options=backgrounds.map((name,i)=>[i+2000,name])
    const custom=Object.keys(resources).filter(path=>/^images\/3[0-2]\d\d\.png$/.test(path))
    for (const path of custom) {
      const id=parseInt(path.slice(7))
      options.push([id,"Picture "+id])
    }
    panel.append(string("Room name",r.name,27,text=>act("name",{text})),
      node("small","Floor "+r.floor+" · Suite "+r.suite),
      field("Background",select("Background",options,v.background,n=>act("background",{id:+n}))),
      node("h3","Open walls"))
    panel.append(row(...["Left","Top","Right","Bottom"].map((name,i)=>
      toggle(name,v.openings[i],on=>act(name.toLowerCase(),{x:Number(on)})))))
    const [left,right] = v.starts
    panel.append(row(numeric("Left entry",left,x=>act("starts",{x,y:right}),0,255),
                     numeric("Right entry",right,y=>act("starts",{x:left,y}),0,255)))
    if (v.background<3000) {
      const tiles=node("details","")
      tiles.append(node("summary","Background tiles"))
      const grid=node("div","",{className:"tiles"})
      v.tiles.forEach((n,id)=>grid.append(numeric("Tile "+(id+1),n,x=>act("tile",{id,x}),0,7)))
      tiles.append(grid)
      panel.append(tiles)
    }
    if (v.first===v.room) panel.append(node("small","The game starts here."))
    else panel.append(button("Start game here",()=>act("first")))
    if (v.rooms.length>1) panel.append(button("Delete room",()=>{
      modal("Delete this room?",node("p",r.name+" and its incoming links will be removed."),
        row(button("Cancel",close),button("Delete room",()=>{close();act("room-")},"danger")))
    },"danger"))
  }
  function house() {
    const values = {name:v.banner,text:v.trailer,x:v.start.h,y:v.start.v}
    const update = delta=>act("house",{...values,...delta})
    panel.append(string("House name",draft.name,60,text=>{
      draft.name=text.trim() || draft.name
      save()
      render()
    }),string("Welcome message",v.banner,255,name=>update({name})),
      string("Completion message",v.trailer,255,text=>update({text})))
    if (!v.classic) panel.append(row(numeric("Start X",values.x,x=>update({x})),numeric("Start Y",values.y,y=>update({y}),0,322)))
    else panel.append(node("small","Glider 4 edits download as a ZIP with the converted house, original artwork and room data."))
  }
  function render() {
    document.title = draft.name+" · House editor"
    $("draft").textContent=draft.name
    $("undo").disabled=!v.undo
    $("redo").disabled=!v.redo
    navigation($("rooms"),v,id=>act("room",{id}))
    $("rooms").append(button("+ Room",newRoom))
    $("details").replaceChildren(node("small",v.objects.length+"/24 objects"),
      toggle("Airflow",air,value=>{air=value;act("air",{x:Number(air)})}),
      toggle("Lighting",dark,value=>{dark=value;act("dark",{x:Number(dark)})}))
    $("tabs").replaceChildren()
    const views = {Add:palette,Object:inspect,Room:room,House:house}
    for (const name in views) {
      const b=button(name,()=>{tab=name;render()})
      b.setAttribute("aria-pressed",name===tab)
      $("tabs").append(b)
    }
    panel.replaceChildren()
    views[tab]()
    highlight()
  }
  $("exit").onclick = () => {
    if (dirty) return modal("Changes not saved",node("p","Download a copy before leaving."),
      row(button("Keep editing",close),button("Download",()=>{download();close()}),button("Leave",()=>{close();exit()})))
    exit()
  }
  $("test").onclick = test
  $("download").onclick=download
  $("undo").onclick=()=>act("undo")
  $("redo").onclick=()=>act("redo")
  session.returnToEditor=()=>{
    $("board").prepend(screen)
    render()
  }
  $("saved").textContent = "Saved in this browser"
  session.returnToEditor()
  if (!info.draft || !session.house.parts) save()
}
