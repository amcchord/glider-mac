import { $, button, close, dialog, field, modal, node, notify, row } from "./ui.js"
import { unlock } from "./audio.js"
import { progress } from "./storage.js"

let sound = true, music = false, airflow = true
const controls = [
  "Fly through rooms, ride vents and avoid hazards. Collect every star in PRO or find the last exit in Glider 4.",
  "Move: ← → or A D. Energize: Shift. Fire: Space. Pause: Escape or P. Gamepad: D-pad or stick, A to fire, B to energize, Start to pause.",
  "Touch: hold an arrow to move. Hold either energy button to boost in that direction. Tap the room to pause."
]
export function help() {
  modal("How to play", ...controls.map(t => node("p",t)),
    node("h3","Your houses"),node("p","Choose Open file or drop a PRO data file, a Glider 4 house with its linked files, or a zipped .glider-house folder. Files and saves stay in this browser."),
    button("Done",close,"primary"))
}
export function leaderboard({info,progress}) {
  const list = node("ol","")
  for (const score of progress.scores || []) list.append(node("li",score.points+" · "+score.title+" · "+new Date(score.date).toLocaleDateString()))
  if (!list.childElementCount) list.append(node("p","No scores on this device yet."))
  modal("High scores",node("h3",info.name),list,button("Done",close))
}
function padInput() {
  const pad = Array.from(navigator.getGamepads?.() || []).find(Boolean)
  if (!pad) return 0
  let result = 0
  const down = i => pad.buttons[i]?.pressed
  if (down(14) || pad.axes[0]<-.35) result |= 1
  if (down(15) || pad.axes[0]>.35) result |= 2
  if (down(1)) result |= 4
  if (down(0)) result |= 8
  if (down(9)) result |= 16
  return result
}

export function start(session,test,resume,back) {
  const {screen,audio,run,info,progress:book} = session
  $("display").replaceChildren(screen)
  const held = new Map()
  const listeners = new AbortController()
  const on = (target,event,fn) => target.addEventListener(event,fn,{signal:listeners.signal})
  let paused = false, ranked = !test, status, raf, last, debt, startHeld = false
  let checkpoint = book.save
  const save = () => progress(info.id,book).catch(e=>notify(e.message))
  function update() {
    $("roomName").textContent = status.title
    $("points").textContent = "Score " + status.score
    let counts = ["Gliders " + Math.max(0,status.lives),"Energy "+status.energy,"Bands "+status.bands]
    if (status.foil) counts.push("Foil "+status.foil)
    if (!info.classic) counts.push("★ "+status.stars)
    $("counters").textContent = counts.join(" · ")
  }
  function clear() {
    held.clear()
    for (const pad of document.querySelectorAll(".pad button")) pad.classList.remove("down")
  }
  function halt() {
    paused = true
    cancelAnimationFrame(raf)
    audio.stop()
    clear()
  }
  function leave() {
    halt()
    listeners.abort()
    dialog.oncancel = null
    close()
    try { session.view = run("stop") } catch { location.reload(); return }
    back()
  }

  function go() {
    if (paused) run("music",{x:Number(music)})
    close()
    unlock()
    paused = false
    audio.start(sound,music)
    last = performance.now()
    debt = 0
    raf = requestAnimationFrame(frame)
  }
  function begin() {
    const args = {x:Number(airflow),y:Number(music)}
    if (test) args.id = session.view.room
    if (resume) {
      args.checkpoint = checkpoint
      ranked = !book.practice
    }
    try {
      status = run("play",args)
      update()
      go()
    } catch(error) { failed(error) }
  }
  function again() {
    ranked = !test
    resume = false
    begin()
  }
  let exitText = "Houses"
  if (test) exitText = "Editor"
  function ended() {
    halt()
    let title = "Out of gliders"
    if (status.state==="won") title = "House complete"
    const nodes = [node("p",status.title+" · Score "+status.score)]
    if (!test) {
      if (ranked && status.score>0) {
        const score = {date:Date.now(),title:status.title,points:status.score}
        book.scores = [...book.scores || [],score].sort((a,b)=>b.points-a.points).slice(0,10)
      }
      delete book.save
      save()
    }
    if (status.state==="lost") {
      nodes.push(button("Retry this room",() => {
        ranked = false
        run("retry")
        go()
      },"primary"))
      if (!test) nodes.push(node("small","Retries are practice only. Scores won’t be recorded."))
    }
    modal(title,...nodes,row(button("Restart",again),button(exitText,leave)))
  }
  function toggle(label,value,change) {
    return field(label,node("input","",{type:"checkbox",checked:value,onchange:e=>change(e.target.checked)}))
  }
  function pause() {
    if (paused) return
    halt()
    const nodes = []
    if (!test) {
      try {
        book.save = run("save")
        book.practice = !ranked
        const saved = node("small","Saving…")
        nodes.push(saved)
        progress(info.id,book).then(()=> saved.textContent="Saved in this browser.").catch(()=> saved.textContent="Couldn’t save in this browser.")
      } catch { nodes.push(node("small","Cannot save during a transition.")) }
    }
    modal("Paused",node("p",status.title),...nodes,
      row(toggle("Sound",sound,v=>sound=v),toggle("Music",music,v=>music=v),
        toggle("Airflow",airflow,v=>{airflow=v;run("airflow",{x:Number(v)})})),
      node("small","← → Move · Shift Energize · Space Fire"),
      row(button(exitText,leave),button("Restart",again),button("Resume",go,"primary")))
  }
  function failed(error) {
    halt()
    console.error(error)
    modal("Can’t play this room",node("p","Check the house file or choose another room."),button(exitText,leave))
  }
  function frame(time) {
    const pad = padInput()
    const pressed = !startHeld && (pad & 16)
    startHeld = !!(pad & 16)
    if (pressed) return pause()
    debt += Math.min(133,time-last)
    last = time
    let input = pad, boost = 0
    for (const action of held.values()) {
      if (action > 16) boost |= action-16
      else input |= action
    }
    if (boost) {
      input |= 4
      if (!(input&3)) input |= boost
    }
    const previous = status
    while (debt>=1000/30) {
      debt -= 1000/30
      try { status = run("step",input) }
      catch(error) { return failed(error) }
      if (status.state!=="flying") { update(); return ended() }
    }
    if (previous !== status) update()
    raf = requestAnimationFrame(frame)
  }

  const keyboard = {ArrowLeft:1,KeyA:1,ArrowRight:2,KeyD:2,ShiftLeft:4,ShiftRight:4,Space:8}
  on(window,"keydown",e => {
    if (paused || e.ctrlKey || e.metaKey || e.altKey) return
    if (["Escape","KeyP"].includes(e.code)) {
      e.preventDefault()
      if (!e.repeat) pause()
    }
    if (keyboard[e.code]) {
      e.preventDefault()
      held.set(e.code,keyboard[e.code])
    }
  })
  on(window,"keyup",e => held.delete(e.code))
  on(window,"blur",pause)
  on(window,"resize",clear)
  on(document,"visibilitychange",() => {if (document.hidden) pause()})
  on(window,"pagehide",pause)
  on($("pause"),"click",pause)
  on(screen,"click",pause)
  dialog.oncancel = e => {
    e.preventDefault()
    if (status?.state==="flying") go()
    else leave()
  }
  for (const [side,dir,arrow] of [["left",1,"←"],["right",2,"→"]]) {
    const buttons = []
    for (const [label,action] of [["Fire",8],[arrow,dir],["Energy",16+dir]]) {
      const pad = button(label,null)
      pad.ariaLabel = label+" "+side
      pad.onpointerdown = e => {
        if (paused) return
        e.preventDefault()
        pad.setPointerCapture(e.pointerId)
        pad.classList.add("down")
        held.set(e.pointerId,action)
      }
      pad.onpointerup = pad.onpointercancel = pad.onlostpointercapture = e => {
        held.delete(e.pointerId)
        pad.classList.remove("down")
      }
      buttons.push(pad)
    }
    $(side).replaceChildren(...buttons)
  }
  begin()
}
