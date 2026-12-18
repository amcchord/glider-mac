import { button, dialog, modal, node, row } from "./ui.js"

const actions=["Move left","Move right","Energize","Fire","Pause"]
const defaults=["ArrowLeft","KeyA","ArrowRight","KeyD","ShiftLeft","ShiftRight","Space","","KeyP",""]
const storageKey="glider.keys.v1"
const labels={ArrowLeft:"←",ArrowRight:"→",ArrowUp:"↑",ArrowDown:"↓",ShiftLeft:"L Shift",
  ShiftRight:"R Shift",Backquote:"`",Minus:"-",Equal:"=",BracketLeft:"[",BracketRight:"]",
  Backslash:"\\",Semicolon:";",Quote:"'",Comma:",",Period:".",Slash:"/",PageUp:"PgUp",PageDown:"PgDn"}
function allowed(code) {
  return typeof code==="string" && (Object.hasOwn(labels,code) ||
    /^(Key[A-Z]|Digit[0-9]|Space|Home|End|Numpad[0-9])$/.test(code))
}
function label(code) {
  return labels[code] || code.replace(/^(Key|Digit)/,"").replace("Numpad","Num ") || "—"
}

let keys=defaults.slice()
try {
  const saved=JSON.parse(localStorage.getItem(storageKey))
  if (Array.isArray(saved) && saved.length===keys.length &&
      saved.every((code,i)=>(i%2===1 && code==="") || (allowed(code) && saved.indexOf(code)===i))) keys=saved
} catch {}

export function actionFor(code) {
  if (!code) return 0
  const index=keys.indexOf(code)
  if (index<0) return 0
  return 1 << Math.floor(index/2)
}

export function keyHints() {
  const list=node("dl","",{className:"keyHints"})
  actions.forEach((action,i)=>{
    const bindings=node("dd","")
    const codes=keys.slice(i*2,i*2+2).filter(Boolean)
    if (i===4) codes.push("Esc")
    for (const code of codes) bindings.append(node("kbd",label(code)))
    list.append(node("dt",action),bindings)
  })
  return list
}

export function keyboardSettings(back) {
  const listeners=new AbortController()
  const signal=listeners.signal
  const grid=node("div","",{className:"keyGrid"})
  const tip="Choose a key, then press its replacement. Escape always pauses."
  const message=node("p",tip,{role:"status"})
  grid.append(node("span",""),node("small","Primary"),node("small","Alternate"))
  const buttons=[]
  let active=-1
  function draw(index=-1,text=tip) {
    active=index
    message.textContent=text
    buttons.forEach((el,i)=>{
      let name=actions[Math.floor(i/2)]+" primary"
      if (i%2) name=actions[Math.floor(i/2)]+" alternate"
      el.textContent=label(keys[i])
      if (i===active) el.textContent="Press…"
      el.ariaLabel=name+": "+el.textContent
      el.setAttribute("aria-pressed",i===active)
    })
  }
  keys.forEach((code,index)=>{
    if (index%2===0) grid.append(node("span",actions[index/2]))
    const el=button("",()=>{
      if (active===index) return draw()
      let text="Press a key. Escape cancels."
      if (index%2) text+=" Backspace clears the alternate."
      draw(index,text)
    })
    buttons.push(el)
    grid.append(el)
  })
  function save(text) {
    try { localStorage.setItem(storageKey,JSON.stringify(keys)) }
    catch { text+=" Changes last until you reload." }
    draw(-1,text)
  }
  function leave() {
    listeners.abort()
    back()
  }
  function capture(event) {
    if (active<0) return
    if (event.code==="Tab") return draw()
    event.stopImmediatePropagation()
    if (event.metaKey || event.altKey || event.ctrlKey) return draw(active,"Choose a single key without modifiers.")
    event.preventDefault()
    if (event.repeat || event.isComposing) return
    const code=event.code
    if (code==="Escape") return draw()
    if ((code==="Backspace" || code==="Delete") && active%2) {
      keys[active]=""
      return save("Alternate key cleared.")
    }
    if (!allowed(code)) return draw(active,"Use a letter, number, arrow, Shift, Space or punctuation.")
    const other=keys.indexOf(code)
    if (other===active) return draw()
    if (other>=0) {
      if (!keys[active] && other%2===0) return draw(active,"That’s a primary key. Change it first.")
      keys[other]=keys[active]
    }
    keys[active]=code
    if (other>=0) return save("Keys swapped.")
    save("Key changed.")
  }
  window.addEventListener("keydown",capture,{capture:true,signal})
  dialog.addEventListener("close",()=>listeners.abort(),{once:true,signal})
  dialog.addEventListener("cancel",e=>{
    e.preventDefault()
    e.stopImmediatePropagation()
    if (active>=0) draw()
    else leave()
  },{capture:true,signal})
  const reset=button("Reset keys",()=>{keys=defaults.slice();save("Default keys restored.")})
  draw()
  modal("Keyboard",grid,message,row(reset,button("Done",leave,"primary")))
}
