import { $, button, close, dialog, modal, node, row } from "./ui.js"
import { icon, tool } from "./tools.js"

const steps = [[-1,0,"left"],[0,1,"above"],[1,0,"right"],[0,-1,"below"]]
const sizes = [[60,46],[100,70],[138,94],[186,124]]
function coord(x,y) { return x+","+y }
function label(r) { return r.name || "Untitled" }

// Mouse users can grab the grid between rooms or drag a tile to pan.
// Leave touch scrolling and keyboard activation to the browser.
function allowPan(view) {
  let start, moved=false
  view.onpointerdown=e=>{
    if (e.pointerType!=="mouse" || e.button!==0) return
    moved=false
    start={x:e.clientX,y:e.clientY,left:view.scrollLeft,top:view.scrollTop}
  }
  view.onpointermove=e=>{
    if (!start || !(e.buttons&1)) return
    const x=e.clientX-start.x,y=e.clientY-start.y
    if (!moved && Math.abs(x)+Math.abs(y)<5) return
    moved=true
    view.setPointerCapture(e.pointerId)
    view.scrollLeft=start.left-x
    view.scrollTop=start.top-y
  }
  view.onpointerup=view.onpointercancel=()=>{start=null}
  const suppressClick=e=>{
    if (moved && e.detail) e.stopPropagation()
    moved=false
  }
  view.addEventListener("click",suppressClick,true)
  return ()=>view.removeEventListener("click",suppressClick,true)
}

export function houseMap({run,preview},go,add) {
  const cache = new Map()
  let state, zoom=2
  const strip = $("mapStrip")
  const stopPan=allowPan(strip)
  const observer = new IntersectionObserver(entries=>{
    for (const {target,isIntersecting} of entries) {
      if (!target.isConnected) continue
      if (!isIntersecting) {
        target.querySelector("canvas")?.remove()
        continue
      }
      const id=Number(target.dataset.room)
      if (!cache.has(id)) {
        if (!run("thumbnail",{id})) continue
        const image=document.createElement("canvas")
        image.width=192
        image.height=121
        image.getContext("2d").drawImage(preview,0,0,image.width,image.height)
        // Keep a few screens of thumbnails, not the entire house.
        if (cache.size>=96) cache.delete(cache.keys().next().value)
        cache.set(id,image)
      }
      const source=cache.get(id)
      const canvas=source.cloneNode()
      canvas.getContext("2d").drawImage(source,0,0)
      target.prepend(canvas)
    }
  })

  function grid(view,level,expanded) {
    for (const old of view.querySelectorAll("[data-room]")) observer.unobserve(old)
    const {room,rooms,first}=state
    const current=rooms.find(r=>r.id===room)
    const lookup=new Map(rooms.map(r=>[coord(r.suite,r.floor),r]))
    const overview=view.classList.contains("overview")
    const cells=rooms.map((r,i)=>({...r,number:i+1}))
    // Only offer empty, legal neighbors of the selected room.
    for (const [dx,dy,side] of steps) {
      const suite=current.suite+dx, floor=current.floor+dy
      if (state.native4) {
        if (side!=="right" || suite!==rooms.length || suite>=328) continue
      } else if (suite<0 || suite>127 || floor< -8 || floor>55 || lookup.has(coord(suite,floor))) continue
      if (!overview && (expanded || !dy)) cells.push({suite,floor,side})
    }
    const [width,height]=sizes[level], dx=width+20, dy=height+16
    const xs=cells.map(c=>c.suite), ys=cells.map(c=>c.floor)
    const west=Math.min(...xs), north=Math.max(...ys)
    const floorplan=node("div","",{className:"floorplan"})
    const columns=Math.max(...xs)-west+1, rows=north-Math.min(...ys)+1
    floorplan.style.width=columns*dx+"px"
    floorplan.style.height=rows*dy+"px"
    if (overview) {
      floorplan.style.width="min(100%,"+columns*66+"px,"+240*columns/rows+"cqh)"
      floorplan.style.height="min(100%,"+rows*48+"px,"+175*rows/columns+"cqw)"
    }
    floorplan.classList.toggle("mini",level===0)
    for (const r of cells) {
      let cell
      if (r.side) {
        cell=tool("plus","Add room "+r.side,()=>add(r.suite,r.floor),true)
        cell.classList.add("emptyRoom")
      } else {
        let name=r.number+". "+label(r)
        if (r.id===first) name+=" · Start"
        const exits=[]
        cell=button("",()=>{
          if (expanded) close()
          go(r.id)
        },"roomTile")
        cell.dataset.room=r.id
        cell.setAttribute("aria-current",String(r.id===room))
        const caption=node("span","",{className:"roomCaption"})
        if (r.id===first) caption.append(icon("house"))
        caption.append(node("b",r.number),node("span",label(r)))
        cell.append(caption)
        steps.forEach(([x,y,side],i)=>{
          if (!r.exits[i]) return
          const neighbor=lookup.get(coord(r.suite+x,r.floor+y))
          const edge=node("span","",{className:"passage "+side})
          if (neighbor?.exits[(i+2)%4]) {
            edge.classList.add("joined")
            exits.push(side+" to "+label(neighbor))
          } else exits.push("open "+side)
          cell.append(edge)
        })
        if (exits.length) name+=" · "+exits.join(", ")
        cell.title=cell.ariaLabel=name
        if (!overview) observer.observe(cell)
        if (r.id===first) cell.classList.add("firstRoom")
      }
      if (overview) {
        Object.assign(cell.style,{width:80/columns+"%",height:80/rows+"%",
          left:(r.suite-west+.1)*100/columns+"%",top:(north-r.floor+.1)*100/rows+"%"})
      } else {
        Object.assign(cell.style,{width:width+"px",height:height+"px",
          left:(r.suite-west)*dx+10+"px",top:(north-r.floor)*dy+8+"px"})
      }
      floorplan.append(cell)
    }
    view.replaceChildren(floorplan)
    center(view)
  }
  function center(view) {
    const current=view.querySelector('[aria-current="true"]')
    if (!current) return
    view.scrollLeft=current.offsetLeft+(current.offsetWidth-view.clientWidth)/2
    view.scrollTop=current.offsetTop+(current.offsetHeight-view.clientHeight)/2
  }

  function expand() {
    const view=node("div","",{className:"mapViewport"})
    allowPan(view)
    const search=node("input","",{type:"search",placeholder:"Find room",ariaLabel:"Find room"})
    const results=node("div","",{className:"roomResults"})
    const find=()=>{
      const q=search.value.trim().toLowerCase()
      results.replaceChildren()
      results.hidden=!q
      if (!q) return
      state.rooms.forEach((r,i)=>{
        if (String(i+1)!==q && !label(r).toLowerCase().includes(q)) return
        results.append(button((i+1)+". "+label(r),()=>{close();go(r.id)}))
      })
      if (!results.childElementCount) results.append(node("small","No matching rooms."))
    }
    search.oninput=find
    search.onkeydown=e=>{if (e.key==="Enter") results.querySelector("button")?.click()}
    find()
    const smaller=tool("minus","Zoom out",()=>resize(-1),true)
    const larger=tool("plus","Zoom in",()=>resize(1),true)
    function resize(delta,overview=false) {
      if (!view.classList.contains("overview")) zoom+=delta
      view.classList.toggle("overview",overview)
      fit.setAttribute("aria-pressed",overview)
      if (overview) key.replaceChildren(node("i","",{className:"mapStart"}),"Start",node("i","",{className:"mapCurrent"}),"Current",node("i","",{className:"joined"}),"Passage")
      else key.replaceChildren(icon("house"),"Start",node("i","",{className:"joined"}),"Passage",node("i",""),"Open wall")
      smaller.disabled=overview || zoom===0
      larger.disabled=!overview && zoom===sizes.length-1
      grid(view,zoom,true)
    }
    const fit=tool("fit","Fit house",()=>resize(0,!view.classList.contains("overview")),true)
    const controls=row(search,smaller,larger,fit,tool("center","Center current room",()=>center(view),true))
    const key=node("div","",{className:"mapKey"})
    const done=button("Done",close,"primary")
    if (matchMedia("(pointer:coarse)").matches) done.autofocus=true
    const footer=row(key,done)
    const box=node("div","",{className:"fullMap"})
    box.append(controls,results,view,footer)
    modal("House map",box)
    resize(0)
    dialog.addEventListener("close",()=>{
      for (const old of view.querySelectorAll("[data-room]")) observer.unobserve(old)
      box.remove()
    },{once:true})
  }

  const total=node("small","")
  const centerButton=tool("center","Center current room",()=>center(strip),true)
  const expandButton=tool("expand","Expand map",expand)
  $("mapTools").replaceChildren(icon("map"),node("h3","House map"),total,centerButton,expandButton)
  return {
    expand,
    render(v,changed) {
      if (state===v) return
      if (changed) cache.clear()
      state=v
      total.textContent=v.rooms.length+" room"
      if (v.rooms.length!==1) total.textContent+="s"
      grid(strip,1,false)
    },
    disconnect() {
      observer.disconnect()
      stopPan()
      strip.replaceChildren()
    }
  }
}
