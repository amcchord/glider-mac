import { $, button, node, notify } from "./ui.js"

// Only pointer-up commits to the editor. Preview frames never enter history,
// so scrolling a palette or losing a finger to a system gesture is safe.
export function positioning(session, selected, select, act, place, startRect, highlight) {
  const overlay=$("overlay"), bar=$("placing")
  let pending, gesture, frame
  const ghost=node("canvas","",{className:"ghost",width:512,height:322})
  const box=node("div","",{className:"mark selected landing"})
  const zoom=node("canvas","",{width:192,height:144})
  const coords=node("span","")
  const lens=node("div","",{className:"lens",ariaHidden:"true"})
  lens.append(zoom,coords)
  function arm(item,entry) {
    if (pending) pending.entry.setAttribute("aria-pressed","false")
    if (pending?.item===item) item=null
    pending=null
    bar.hidden=!item
    $("details").hidden=!!item
    if (!item) return
    pending={item,entry}
    entry.setAttribute("aria-pressed","true")
    bar.replaceChildren(node("span","Tap room to place "+item.name),button("Cancel",()=>arm()))
    $("board").scrollIntoView({block:"nearest"})
  }
  function point(e) {
    const b=overlay.getBoundingClientRect()
    return {x:(e.clientX-b.left)*512/b.width,y:(e.clientY-b.top)*322/b.height}
  }
  function hit(e) {
    const {x,y}=point(e)
    const v=session.view, scale=overlay.clientWidth/512
    const options=v.objects.filter(o=>o.rect)
    if (v.room===v.first && !v.classic) options.push({start:true,rect:startRect()})
    const ranked=options.map(o=>{
      const r=o.rect
      const dx=Math.max(r.left-x,x-r.right,0), dy=Math.max(r.top-y,y-r.bottom,0)
      const area=(r.right-r.left)*(r.bottom-r.top)
      const distance=Math.hypot(dx,dy)*scale
      let reach=4*scale
      if (e.pointerType==="touch") reach=22
      const active=!o.start && selected()===o.slot
      return {o,distance,area,active,reach}
    }).filter(c=>c.distance<=c.reach)
    return ranked.sort((a,b)=>a.distance-b.distance || Number(b.active)-Number(a.active) || a.area-b.area)[0]?.o
  }
  function begin(event,target,data) {
    const {x,y}=point(event)
    gesture={...data,x,y,cx:event.clientX,cy:event.clientY,id:event.pointerId,
      touch:event.pointerType==="touch",target}
    if (data.object && !data.object.start && data.object.slot===selected()) {
      const fields=$("panel").querySelectorAll(".position input")
      gesture.fields=Array.from(fields,input=>({input,original:input.value}))
    }
    target.setPointerCapture(event.pointerId)
  }
  function clean() {
    for (const {input,original} of gesture?.fields || []) input.value=original
    cancelAnimationFrame(frame)
    frame=null
    ghost.remove()
    lens.remove()
    box.remove()
    overlay.classList.remove("moving")
  }
  function cancel(event) {
    if (event && event.pointerId!==gesture?.id) return
    if (gesture) {
      clean()
      gesture=null
      highlight()
    }
    if (!event) arm()
  }
  function distance(e) {
    return Math.hypot(e.clientX-gesture.cx,e.clientY-gesture.cy)
  }
  function command(e) {
    const g=gesture, p=point(e), r=g.object?.rect
    if (g.item) {
      if (p.x<0 || p.y<0 || p.x>512 || p.y>322) return
      let x=Math.round(p.x),y=Math.round(p.y)
      const size=g.item.size
      if (size && !session.view.native4) {
        const w=size.right-size.left,h=size.bottom-size.top
        x=Math.max(Math.floor(w/2),Math.min(512-Math.ceil(w/2),x))
        y=Math.max(Math.floor(h/2),Math.min(322-Math.ceil(h/2),y))
      }
      return {op:"add",args:{id:g.item.id,x,y}}
    }
    if (!r) return
    const v=session.view
    const x=Math.round(Math.max(-r.left,Math.min(512-r.right,p.x-g.x)))
    let y=Math.round(Math.max(-r.top,Math.min(322-r.bottom,p.y-g.y)))
    if (v.native4) {
      y=Math.round(Math.max(11-r.top,Math.min(312-r.bottom,p.y-g.y)))
      if ([8,9,10,44,45].includes(g.object.id)) y=0
    }
    if (g.object.start) return {op:"house",args:{name:v.banner,text:v.trailer,x:r.left+x,y:r.top+y}}
    return {op:"move",args:{id:g.object.slot,x,y}}
  }
  function magnify(rect,x) {
    // Show the actual landing point, including floor/ceiling constraints,
    // in the top corner away from the finger.
    const midX=(rect.left+rect.right)/2, midY=(rect.top+rect.bottom)/2
    lens.classList.toggle("east",x<256)
    const ctx=zoom.getContext("2d")
    ctx.imageSmoothingEnabled=false
    ctx.fillStyle="#04071a"
    ctx.fillRect(0,0,192,144)
    ctx.drawImage(ghost,midX-32,midY-24,64,48,0,0,192,144)
    if (gesture.object?.start) ctx.drawImage(overlay.querySelector(".start"),24,42,144,60)
    ctx.strokeStyle="#ff9922"
    ctx.lineWidth=2
    ctx.strokeRect(96+(rect.left-midX)*3,72+(rect.top-midY)*3,(rect.right-rect.left)*3,(rect.bottom-rect.top)*3)
    coords.textContent="X "+rect.left+"  Y "+rect.top
    overlay.append(lens)
  }
  function draw(e) {
    const cmd=command(e)
    if (!cmd) return clean()
    const {op,args}=cmd
    let rect
    if (op==="house") {
      rect={left:args.x,top:args.y,right:args.x+48,bottom:args.y+20}
      place(overlay.querySelector(".start"),rect)
      ghost.getContext("2d").drawImage(session.screen,0,0)
    } else {
      let action="previewMove"
      if (op==="add") action="previewAdd"
      rect=session.run(action,args)
      if (!rect) return clean()
      ghost.getContext("2d").drawImage(session.preview,0,0)
      overlay.prepend(ghost)
    }
    overlay.classList.add("moving")
    gesture.fields?.forEach(({input},i)=>{input.value=[rect.left,rect.top][i]})
    place(box,rect)
    overlay.append(box)
    if (gesture.touch) magnify(rect,point(e).x)
  }
  function move(e) {
    if (e.pointerId!==gesture?.id) return
    if (!gesture.moved) {
      let slop=2
      if (gesture.touch) slop=6
      if (distance(e)<slop) return
      gesture.moved=true
    }
    gesture.last=e
    if (!frame) frame=requestAnimationFrame(()=>{
      frame=null
      try { draw(gesture.last) }
      catch (error) { cancel();notify(error.message) }
    })
  }
  function end(e) {
    if (e.pointerId!==gesture?.id) return
    const g=gesture
    // Use the release position even when the last animation frame has
    // not fired. A tap should ignore the few pixels of natural finger drift.
    let release=e
    const moved=g.moved || distance(e)>=6
    if (g.touch && !moved) release={clientX:g.cx,clientY:g.cy}
    const cmd=command(release)
    clean()
    gesture=null
    if (g.item) {
      if (!cmd) return
      arm()
      act(cmd.op,cmd.args)
      return
    }
    if (!g.object) {
      if (!g.moved) select()
      return
    }
    if (cmd && moved) {
      const {op,args}=cmd
      const v=session.view
      if (op==="house" && (args.x!==v.start.h || args.y!==v.start.v)) return act(op,args)
      if (op==="move" && (args.x || args.y)) return act(op,args)
    }
    select(g.object)
  }
  function track(target) {
    target.onpointermove=move
    target.onpointerup=end
    target.onpointercancel=target.onlostpointercapture=cancel
  }
  track(overlay)
  overlay.onpointerdown=e=>{
    if (gesture || e.button!==0 || !e.isPrimary) return
    if (pending) {
      begin(e,overlay,{item:pending.item})
      draw(e)
    } else begin(e,overlay,{object:hit(e)})
  }
  function bind(entry,item) {
    let touch=false,skipClick=false
    entry.onpointerdown=e=>{
      if (gesture || e.button!==0 || !e.isPrimary) return
      touch=e.pointerType!=="mouse"
      skipClick=false
      if (!touch) return
      if (session.view.objects.length>=limit()) return
      begin(e,entry,{item})
    }
    track(entry)
    entry.onpointerup=e=>{
      if (e.pointerId!==gesture?.id) return
      skipClick=gesture.moved
      end(e)
    }
    entry.onclick=e=>{
      if (gesture || (skipClick && e.detail)) return
      if (!touch || !e.detail) return act("add",{id:item.id})
      if (session.view.objects.length>=limit()) return notify("This room is full. Delete an object first.")
      arm(item,entry)
    }
  }
  function limit() {
    if (session.view.native4) return 16
    return 24
  }
  function onKey(e) { if (e.key==="Escape") cancel() }
  function interrupt() { if (gesture) cancel() }
  window.addEventListener("blur",interrupt)
  window.addEventListener("resize",interrupt)
  window.addEventListener("keydown",onKey)
  function disconnect() {
    cancel()
    window.removeEventListener("blur",interrupt)
    window.removeEventListener("resize",interrupt)
    window.removeEventListener("keydown",onKey)
  }
  return {point,bind,cancel,disconnect}
}
