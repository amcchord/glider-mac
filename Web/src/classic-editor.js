import { button, close, field, modal, node, row, select } from "./ui.js"

export function partLabel(index) {
  return "Part "+(Math.floor(index/40)+1)+" · Room "+(index%40+1)
}

export function appendClassic(v,starterVents,add) {
  const name=node("input","",{placeholder:"Untitled Room",maxLength:24})
  const connect=node("input","",{type:"checkbox",checked:true})
  const vents=node("input","",{type:"checkbox",checked:starterVents})
  const n=v.rooms.length
  const create=button("Add room",()=>{
    close()
    add({name:name.value.trim() || undefined,vents:vents.checked,connect:connect.checked})
  },"primary")
  name.onkeydown=e=>{if (e.key==="Enter" && !e.isComposing) create.click()}
  let hint=partLabel(n)+" · After "+v.rooms.at(-1).name
  if (n%40===0) hint="Room "+(n+1)+" starts a new linked file. Download saves all parts together."
  modal("Add room",node("p",hint),field("Room name",name),
    field("Open the adjoining walls",connect),field("Add starter vents",vents),
    row(button("Cancel",close),create))
}

export function classicRoom(panel,v,act,numeric,toggle) {
  const [kind,count,delay]=v.hazard
  const condition=select("Room starts",[[0,"Lights and air on"],[1,"Air off"],[2,"Lights off"]],
    v.condition,x=>act("condition",{x:+x}))
  const hazard=select("Flying hazards",[[-1,"None"],[0,"Darts"],[1,"Helicopters"],[2,"Balloons"]],
    kind,value=>{
      let x=Math.max(1,count)
      if (value==="-1") x=0
      act("hazard",{id:+value,x,y:delay})
    })
  panel.append(node("h3","Open walls"),row(
    toggle("Left",v.openings[0],on=>act("left",{x:Number(on)})),
    toggle("Right",v.openings[2],on=>act("right",{x:Number(on)}))))
  if (v.room===v.rooms.length-1) panel.append(node("small","An open right wall here finishes the house."))
  panel.append(field("Room starts",condition),field("Flying hazards",hazard))
  if (kind>=0) panel.append(row(
    numeric("Count",count,x=>act("hazard",{id:kind,x,y:delay}),1,16),
    numeric("Delay (ticks)",delay,y=>act("hazard",{id:kind,x:count,y}),0,32767)))
}

export function classicSettings(panel,v,o,act,numeric,toggle) {
  const {amount,extra,isOn}=o.original, id=o.slot, kind=o.id
  const update=op=>x=>act(op,{id,x:Number(x)})
  const value=(name,min=0,max=32767)=>panel.append(numeric(name,amount,update("amount"),min,max))
  if ([5,44,45].includes(kind) || (kind===10 && !isOn)) {
    const base=Math.floor(v.room/40)*40
    const options=v.rooms.slice(base,base+80).map(r=>[r.id-base+1,(r.id+1)+". "+r.name])
    let op="amount",current=amount
    if (kind===10) { op="extra";current=extra }
    panel.append(field("Destination",select("Destination",[[0,"Finish house"],...options],current,update(op))))
  }
  if (kind===28) {
    const options=v.objects.filter(t=>[12,13,27].includes(t.id)).map(t=>[t.slot+1,(t.slot+1)+". "+t.name])
    panel.append(field("Controls",select("Controls",[[0,"Unlinked"],...options],amount,update("amount"))))
    if (!options.length) panel.append(node("small","Add a fan or shredder in this room to connect the switch."))
  }
  if ([1,2,4,5,6,19,37,41].includes(kind)) {
    const {left,top,bottom,right}=o.rect
    const w=right-left,h=bottom-top
    panel.append(row(numeric("Width",w,x=>act("size",{id,x,y:h}),4,512-left),
      numeric("Height",h,y=>act("size",{id,x:w,y}),4,312-top)))
  }
  if ([16,17,19].includes(kind)) value("Points",1)
  if (kind===20) value("Energy",1)
  if (kind===21) value("Rubber bands",1)
  if ([25,36].includes(kind)) value("Delay (ticks)",1)
  if ([32,33,35].includes(kind)) panel.append(numeric("Delay (ticks)",extra,update("extra"),1,32767))
  if ([12,13,18].includes(kind)) value("End X",0,512)
  if ([8,9,11,32,33,34,35].includes(kind) || (kind===10 && isOn)) {
    panel.append(numeric("End Y",amount-13,n=>update("amount")(n+13),0,312))
  }
  if (kind===10) panel.append(toggle("Outlet duct",isOn,update("power")))
  if (kind===37) panel.append(toggle("Open window",isOn,update("power")))
  if (kind===18) panel.append(toggle("Standing",isOn,update("power")))
  if ([12,13,27].includes(kind)) panel.append(toggle("Starts on",isOn,update("power")))
}
