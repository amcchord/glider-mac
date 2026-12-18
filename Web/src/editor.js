import { $, button, close, field, modal, navigation, node, notify, row, select } from "./ui.js"
import { archive, fileStem } from "./files.js"
import { houseMap } from "./house-map.js"
import { icon, tool } from "./tools.js"
import { sprite } from "./sprites.js"
import { positioning } from "./positioning.js"
import { appendClassic, classicRoom, classicSettings, partLabel } from "./classic-editor.js"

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
  let v = session.view, slot, tab = "Add", group = catalog[0].group
  let air = false, dark = false, dirty = false, revision = 0
  let query = ""
  let starterVents = session.house.vents ?? false
  const icons = new Map()
  const map = houseMap(session,id=>act("room",{id}),newRoom)
  for (const [id,key] of Object.entries({exit:"back",undo:"undo",redo:"redo",download:"download",test:"play"})) {
    const el=$(id)
    if (el.querySelector("svg")) continue
    el.classList.add("tool")
    el.title=el.textContent
    el.prepend(icon(key))
  }

  if (!info.draft) {
    session.info = {id:crypto.randomUUID(),name:info.name+" copy",draft:true,classic:info.classic}
    session.progress = {}
  }
  const draft = session.info
  function snapshot() {
    const {data,sidecar,parts} = run("export",{name:fileStem(draft.name)})
    draft.rooms = v.rooms.length
    if (parts) {
      session.house = {name:draft.name,parts:parts.map(p=>p.data),partNames:parts.map(p=>p.name),
        classic:true,resources:{},vents:starterVents}
    } else {
      session.house = {name:draft.name,parts:[data],sidecar,bounds:session.house.bounds,classic:v.classic,resources,vents:starterVents}
    }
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
    position.cancel()
    try {
      const next = run(op,args)
      if (next.message) notify(next.message)
      if (next.error) return
      v = next
      session.view = v
      if (op==="room") {
        slot = undefined
        if (tab==="Object") tab="Add"
      }
      else if (op!=="air" && op!=="dark") {
        slot = v.selected
        save()
      }
      if (op==="add" || op==="duplicate" || op==="move") tab="Object"
      if (op==="house") tab="House"
      render(op!=="room" && op!=="air" && op!=="dark")
      if (op==="add" || op==="duplicate" || op==="room" || op==="room+") {
        $("board").scrollIntoView({block:"nearest"})
      }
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
      const start=sprite("plane")
      start.classList.add("start")
      start.title="Drag to set the starting position"
      place(start,startRect())
      overlay.append(start)
    }
  }
  function startRect() {
    return {left:v.start.h,top:v.start.v,right:v.start.h+48,bottom:v.start.v+20}
  }
  const position=positioning(session,()=>slot,obj=>{
    slot=obj?.slot
    if (obj?.start) tab="House"
    else if (obj) tab="Object"
    else if (tab==="Object") tab="Add"
    render()
  },act,place,startRect,highlight)
  function picture(item) {
    if (icons.has(item.id)) return icons.get(item.id)
    const sample=node("span","",{className:"swatch",ariaHidden:"true"})
    icons.set(item.id,sample)
    if (item.hidden) {
      sample.classList.add("invisible")
      sample.textContent=item.hidden
      return sample
    }
    const r=run("icon",{id:item.id})
    if (!r) return sample
    item.size=r
    const w=r.right-r.left, h=r.bottom-r.top
    const scale=Math.min(2,60/w,35/h)
    const canvas=node("canvas","",{width:144,height:84})
    const ctx=canvas.getContext("2d")
    ctx.imageSmoothingEnabled=scale<1
    ctx.fillStyle="#ccc"
    ctx.fillRect(0,0,144,84)
    ctx.drawImage(session.preview,r.left+w/2-36/scale,r.top+h/2-21/scale,72/scale,42/scale,0,0,144,84)
    sample.append(canvas)
    return sample
  }
  const mime="application/x-glider-object"
  overlay.ondragover=e=>{
    if (!e.dataTransfer.types.includes(mime)) return
    e.preventDefault()
    e.dataTransfer.dropEffect="copy"
  }
  overlay.ondrop=e=>{
    const value=e.dataTransfer.getData(mime)
    if (!value || !catalog.some(item=>item.id===+value)) return
    e.preventDefault()
    e.stopPropagation()
    const {x,y}=position.point(e)
    act("add",{id:+value,x:Math.round(x),y:Math.round(y)})
  }
  function palette() {
    const groups = [...new Set(catalog.map(item=>item.group))]
    const category=select("Object category",groups.map(g=>[g,g]),group,g=>{
      group=g
      query=""
      search.value=""
      showItems()
    })
    const search=node("input","",{type:"search",value:query,placeholder:"Find object",ariaLabel:"Find object"})
    const grid=node("div","",{className:"palette"})
    function showItems() {
      position.cancel()
      grid.replaceChildren()
      const q=query.trim().toLowerCase()
      for (const item of catalog) {
        if (q) {
          if (!(item.name+" "+item.group).toLowerCase().includes(q)) continue
        } else if (item.group!==group) continue
        const entry=button("")
        entry.append(picture(item),node("span",item.name))
        position.bind(entry,item)
        entry.draggable=true
        entry.ondragstart=e=>{
          e.dataTransfer.setData(mime,String(item.id))
          e.dataTransfer.effectAllowed="copy"
        }
        grid.append(entry)
      }
      if (!grid.childElementCount) grid.append(node("small","No matching objects."))
    }
    search.oninput=()=>{query=search.value;showItems()}
    search.onkeydown=e=>{if(e.key==="Enter") grid.querySelector("button")?.click()}
    let hint="Click to add or drag into the room."
    if (matchMedia("(any-pointer:coarse)").matches) hint="Tap an object, then tap the room. Or drag the picture."
    panel.append(row(category,search),node("small",hint),grid)
    showItems()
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
    const kind = Object.keys(o.data || {})[0]
    const change = () => act("object",{id,bytes:[...bytes]})
    const short = (name,i,min=0,max=1024) => numeric(name,data.getInt16(i),n=>{data.setInt16(i,n);change()},min,max)
    const byte = (name,i) => numeric(name,bytes[i],n=>{bytes[i]=n;change()},0,255)
    const powered = (i,j) => toggle("Starts on",!!bytes[i],v=>{bytes[i]=bytes[j]=Number(v);change()})
    if (o.rect) {
      const {left,top} = o.rect
      const yField=numeric("Y",top,n=>act("move",{id,y:n-top}),-322,322)
      const fixed=v.native4 && [8,9,10,44,45].includes(o.id)
      if (fixed) yField.querySelector("input").disabled=true
      const fields=row(numeric("X",left,n=>act("move",{id,x:n-left}),-512),yField)
      fields.classList.add("position")
      panel.append(fields)
      const nudge=row()
      nudge.classList.add("nudge")
      for (const [direction,label,x,y] of [["left","←",-1,0],["up","↑",0,-1],["down","↓",0,1],["right","→",1,0]]) {
        if (fixed && y) continue
        const b=button(label,()=>act("move",{id,x,y}))
        b.title=b.ariaLabel="Move "+direction+" one pixel"
        let topLimit=0, bottomLimit=322
        if (v.native4) { topLimit=11;bottomLimit=312 }
        b.disabled=(x<0 && left<=0) || (x>0 && o.rect.right>=512) ||
          (y<0 && top<=topLimit) || (y>0 && o.rect.bottom>=bottomLimit)
        nudge.append(b)
      }
      panel.append(nudge)
    }
    if (v.native4) classicSettings(panel,v,o,act,numeric,toggle)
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
    const remove=tool("remove","Delete",()=>act("delete",{id}))
    remove.classList.add("danger")
    panel.append(row(tool("duplicate","Duplicate",()=>act("duplicate",{id})),remove))
  }

  function newRoom(x,y) {
    if (v.native4) return appendClassic(v,starterVents,args=>{
      tab="Room"
      starterVents=args.vents
      act("room+",args)
    })
    const current = v.rooms.find(r=>r.id===v.room)
    const taken=(suite,floor)=>v.rooms.some(r=>r.suite===suite && r.floor===floor)
    if (x===undefined) {
      y=current.floor
      x=current.suite+1
      if (x>127 || taken(x,y)) {
        x=current.suite-1
        if (x<0 || x>127 || taken(x,y)) {
          x=0
          while (taken(x,y) && x<128) x++
          if (x===128) { x=0; y=Math.min(55,y+1) }
        }
      }
    }
    const name=node("input","",{placeholder:"Untitled Room",maxLength:27})
    const floor=node("input","",{type:"number",min:-8,max:55,value:y,required:true})
    const suite=node("input","",{type:"number",min:0,max:127,value:x,required:true})
    const connect=node("input","",{type:"checkbox",checked:true})
    const vents=node("input","",{type:"checkbox",checked:starterVents})
    const option=field("Open the adjoining walls",connect)
    const hint=node("p","")
    const create=button("Add room",()=>{
      close()
      tab="Room"
      starterVents=vents.checked
      act("room+",{name:name.value.trim() || undefined,x:+suite.value,y:+floor.value,
        vents:starterVents,connect:connect.checked && !option.hidden})
    },"primary")
    function check() {
      const dx=+suite.value-current.suite, dy=+floor.value-current.floor
      const invalid=!suite.checkValidity() || !floor.checkValidity()
      const occupied=taken(+suite.value,+floor.value)
      create.disabled=invalid || occupied
      option.hidden=create.disabled || dy!==0 || Math.abs(dx)!==1
      if (invalid) hint.textContent="Use floors −8 to 55 and suites 0 to 127."
      else if (occupied) hint.textContent="There’s already a room here."
      else if (dy) hint.textContent="Use stairs or a duct to connect different floors."
      else if (option.hidden) hint.textContent="This room is not next to the current room."
      else if (dx>0) hint.textContent="To the right of "+current.name+"."
      else hint.textContent="To the left of "+current.name+"."
    }
    floor.oninput=suite.oninput=check
    name.onkeydown=e=>{if (e.key==="Enter" && !e.isComposing) create.click()}
    check()
    modal("Add room",field("Room name",name),row(field("Floor",floor),field("Suite",suite)),
      hint,option,field("Add starter vents",vents),
      row(button("Cancel",close),create))
  }
  function room() {
    const r=v.rooms.find(r=>r.id===v.room)
    const options=backgrounds.map((name,i)=>[i+2000,name])
    const custom=Object.keys(resources).filter(path=>/^images\/3[0-2]\d\d\.png$/.test(path))
    for (const path of custom) {
      const id=parseInt(path.slice(7))
      options.push([id,"Picture "+id])
    }
    if (v.native4) {
      const classic=Array.from({length:10},(_,i)=>[3000+i,"Glider 4 · "+(i+1)])
      panel.append(string("Room name",r.name,24,text=>act("name",{text})),
        node("small",partLabel(v.room)),
        field("Background",select("Background",classic,v.background,n=>act("background",{id:+n}))))
      classicRoom(panel,v,act,numeric,toggle)
    } else {
      panel.append(string("Room name",r.name,27,text=>act("name",{text})),
        node("small","Floor "+r.floor+" · Suite "+r.suite),
        field("Background",select("Background",options,v.background,n=>act("background",{id:+n}))),
        node("h3","Open walls"))
      proWalls()
    }
    if (v.background<3000 || v.native4) {
      const tiles=node("details","")
      tiles.append(node("summary","Background tiles"))
      const grid=node("div","",{className:"tiles"})
      v.tiles.forEach((n,id)=>grid.append(numeric("Tile "+(id+1),n,x=>act("tile",{id,x}),0,7)))
      tiles.append(grid)
      panel.append(tiles)
    }
    if (v.first===v.room) panel.append(node("small","The game starts here."))
    else if (!v.native4) panel.append(button("Start game here",()=>act("first")))
    if (v.rooms.length>1) panel.append(button("Delete room",()=>{
      let note=r.name+" and its incoming links will be removed."
      if (v.native4) note="Delete "+r.name+" and renumber the remaining rooms?"
      modal("Delete this room?",node("p",note),
        row(button("Cancel",close),button("Delete room",()=>{close();act("room-")},"danger")))
    },"danger"))
  }
  function proWalls() {
    const fixedSides=[2009,2010,2013,2016,2017].includes(v.background)
    const walls=row()
    for (const [i,name] of ["Left","Top","Right","Bottom"].entries()) {
      const label=toggle(name,v.openings[i],on=>act(name.toLowerCase(),{x:Number(on)}))
      if ((i%2===1 && v.background<3000) || fixedSides) label.querySelector("input").disabled=true
      walls.append(label)
    }
    panel.append(walls)
    if (v.background<3000) panel.append(node("small","The background sets the fixed openings."))
    const [left,right] = v.starts
    panel.append(row(numeric("Left entry",left,x=>act("starts",{x,y:right}),0,255),
                     numeric("Right entry",right,y=>act("starts",{x:left,y}),0,255)))
  }
  function house() {
    const values = {name:v.banner,text:v.trailer,x:v.start.h,y:v.start.v}
    const update = delta=>act("house",{...values,...delta})
    let format="Glider PRO"
    if (v.classic) format="Glider 4"
    panel.append(node("h3",format),string("House name",draft.name,60,text=>{
      draft.name=text.trim() || draft.name
      save()
      render()
    }))
    if (v.native4) {
      panel.append(node("small","Start in room 1. Fly through the last room’s right wall to finish."))
      if (v.rooms.length>40) panel.append(node("small","Download includes "+Math.ceil(v.rooms.length/40)+" linked files in one ZIP. Keep them together."))
      else panel.append(node("small","Download saves a .glider4 file. A new linked file starts after 40 rooms."))
      return
    }
    panel.append(string("Welcome message",v.banner,255,name=>update({name})),
      string("Completion message",v.trailer,255,text=>update({text})))
    if (!v.classic) panel.append(row(numeric("Start X",values.x,x=>update({x}),0,464),numeric("Start Y",values.y,y=>update({y}),0,302)),
      node("small","Drag the glider in the starting room to move it."))
    else panel.append(node("small","Glider 4 edits download as a ZIP with the converted house, original artwork and room data."))
  }
  function render(changed=false) {
    position.cancel()
    const aside=panel.closest("aside")
    if (aside.dataset.tab!==tab) aside.scrollTop=0
    aside.dataset.tab=tab
    document.title = draft.name+" · House editor"
    $("draft").textContent=draft.name
    $("undo").disabled=!v.undo
    $("redo").disabled=!v.redo
    navigation($("rooms"),v,id=>act("room",{id}))
    const addRoom=button("+ Room",()=>newRoom())
    if (v.native4 && v.rooms.length>=328) addRoom.disabled=true
    addRoom.title="Add room"
    $("rooms").append(addRoom)
    const showMap=tool("map","House map",map.expand,true)
    showMap.id="showMap"
    $("rooms").append(showMap)
    map.render(v,changed)
    let maxObjects=24
    if (v.native4) maxObjects=16
    let era="PRO"
    if (v.classic) era="Glider 4"
    const count=node("small","")
    count.append(node("span",era+" · "),v.objects.length+"/"+maxObjects+" objects")
    $("details").replaceChildren(count,
      toggle("Airflow",air,value=>{air=value;act("air",{x:Number(air)})}),
      toggle("Lighting",dark,value=>{dark=value;act("dark",{x:Number(dark)})}))
    $("tabs").replaceChildren()
    const views = {Add:palette,Object:inspect,Room:room,House:house}
    for (const name in views) {
      const b=tool(name.toLowerCase(),name,()=>{tab=name;render()})
      b.setAttribute("aria-pressed",name===tab)
      $("tabs").append(b)
    }
    panel.replaceChildren()
    views[tab]()
    highlight()
  }
  function leave() {
    position.disconnect()
    map.disconnect()
    exit()
  }
  $("exit").onclick = () => {
    if (dirty) return modal("Changes not saved",node("p","Download a copy before leaving."),
      row(button("Keep editing",close),button("Download",()=>{download();close()}),button("Leave",()=>{close();leave()})))
    leave()
  }
  $("test").onclick = ()=>{position.cancel();test()}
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
