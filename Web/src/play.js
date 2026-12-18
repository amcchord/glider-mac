import { $, button, close, dialog, field, modal, node, notify, row } from "./ui.js"
import { levels, setVolume, unlock } from "./audio.js"
import { scoreboard } from "./scoreboard.js"
import { sprite } from "./sprites.js"
import { progress } from "./storage.js"
import { leaderboard, scoreOffer, startTicket } from "./scores.js"
import { actionFor, keyHints, keyboardSettings } from "./keyboard.js"

let airflow = true
function mixer(audio) {
  const group = node("div","",{className:"mixer"})
  for (const [channel,label] of [["effects","Sound effects"],["music","Music"]]) {
    const input = node("input","",{type:"range",min:0,max:100,value:levels[channel],ariaLabel:label})
    const level = node("span","",{className:"level"})
    const show = () => {
      input.style.setProperty("--level",input.value+"%")
      let text = input.value+"%"
      if (+input.value===0) text = "Off"
      level.textContent = text
      input.setAttribute("aria-valuetext",text)
    }
    show()
    input.oninput = () => { setVolume(channel,+input.value); show() }
    input.onchange = () => audio?.sample(channel)
    const control = field(label,input)
    control.append(level)
    group.append(control)
  }
  return group
}
export function soundSettings(audio) {
  modal("Sound",mixer(audio),button("Done",close,"primary"))
  dialog.addEventListener("close",()=>audio?.quietPreview(),{once:true})
}
const controls = [
  "Fly through rooms, ride vents and avoid hazards. Collect every star in PRO or find the last exit in Glider 4.",
  "Touch: hold an arrow to move. Press either Energy pad to boost while steering, or press it alone to boost to that side. Tap the room to pause.",
  "Gamepad: steer with the D-pad or stick. A fires, B energizes and Start pauses or resumes."
]
export function help() {
  modal("How to play", node("p",controls[0]),keyHints(),button("Keyboard",()=>keyboardSettings(help)),
    ...controls.slice(1).map(t => node("p",t)),
    node("h3","Your houses"),node("p","Choose Houses → Open file or drop a PRO data file, a Glider 4 house with its linked files, or a zipped .glider-house folder. Files and saves stay in this browser."),
    button("Done",close,"primary"))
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
  const contacts = new Map()
  const listeners = new AbortController()
  const on = (target,event,fn,options) => target.addEventListener(event,fn,{...options,signal:listeners.signal})
  let paused = false, ranked = !test, status, raf, last, debt, startHeld = false
  const checkpoint = book.save
  const save = () => progress(info.id,book).catch(e=>notify(e.message))
  const update = scoreboard(session)
  function clear() {
    held.clear()
    for (const pad of contacts.values()) pad.classList.remove("down")
    contacts.clear()
  }
  function release(id) {
    const pad = contacts.get(id)
    if (!pad) return
    contacts.delete(id)
    held.delete(id)
    if (![...contacts.values()].includes(pad)) pad.classList.remove("down")
  }
  function press(id,pad,action) {
    release(id)
    contacts.set(id,pad)
    held.set(id,action)
    pad.classList.add("down")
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

  let musicBeforePause, pausePanel, ticket, returnPanel
  function scores(back,result) {
    returnPanel=back
    pausePanel="scores"
    leaderboard(session,back,result)
  }
  function go(continuing=false) {
    cancelAnimationFrame(raf)
    pausePanel = undefined
    if (continuing && musicBeforePause !== (levels.music>0)) {
      run("music",{x:Number(levels.music>0)})
      audio.music(levels.music>0)
    }
    close()
    unlock()
    paused = false
    audio.start(continuing)
    last = performance.now()
    debt = 0
    raf = requestAnimationFrame(frame)
  }
  function begin() {
    const args = {x:Number(airflow),y:Number(levels.music>0)}
    if (test) args.id = session.view.room
    if (resume) {
      args.checkpoint = checkpoint
      ranked = !book.practice
    }
    try {
      status = run("play",args)
      ticket=undefined
      if (ranked && session.catalog.includes(info)) {
        let prior
        if (resume) prior=book.ticket
        ticket=startTicket(info,prior)
      }
      update(status)
      go()
    } catch(error) { failed(error) }
  }
  function again() {
    ranked = !test
    resume = false
    begin()
  }
  function confirmRestart() {
    pausePanel = "restart"
    audio.quietPreview()
    const cancel = button("Cancel",showPause)
    let prompt = "Start again from the beginning of "+info.name+"?"
    if (test) prompt = "Start this room test again?"
    modal("Restart?",node("p",prompt),row(cancel,button("Restart",again,"danger")))
    cancel.focus()
  }
  let exitText = "Houses"
  if (test) exitText = "Editor"
  function ended() {
    halt()
    let title = "Out of gliders"
    if (status.state==="won") title = "House complete"
    const nodes = [flightSummary()]
    function showEnd() {
      pausePanel="end"
      modal(title,...nodes,row(button("Restart",again),button(exitText,leave)))
    }
    if (!test) {
      if (ranked && status.score>0) {
        const score = {date:Date.now(),title:status.title,points:status.score}
        book.scores = [...book.scores || [],score].sort((a,b)=>b.points-a.points).slice(0,10)
        const room=session.view.rooms.findIndex(r=>r.id===status.room)+1
        if (ticket && room>0) nodes.push(scoreOffer(session,ticket,status.score,room,result=>scores(showEnd,result)))
      }
      delete book.save
      delete book.ticket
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
    if (!test) nodes.push(button("High scores",()=>scores(showEnd)))
    showEnd()
  }
  let saved
  function pause() {
    if (paused) return audio.quietPreview()
    paused = true
    cancelAnimationFrame(raf)
    clear()
    audio.pause()
    musicBeforePause = levels.music>0
    saved = node("small","Room test · No saves or scores")
    if (!test) {
      try {
        book.save = run("save")
        book.practice = !ranked
        book.ticket = ticket?.value
        const message = saved
        message.textContent = "Saving…"
        progress(info.id,book).then(()=> {
          message.textContent = "Saved in this browser."
          if (!ranked) message.textContent += " Practice only."
        }).catch(()=> message.textContent="Not saved. Browser storage unavailable.")
      } catch { saved.textContent = "Not saved. Resume and pause again in flight." }
    }
    showPause()
    raf = requestAnimationFrame(pausedPad)
  }
  function pausedPad() {
    const pressed = !!(padInput() & 16)
    const resume = pausePanel==="pause" && pressed && !startHeld && document.hasFocus()
    startHeld = pressed
    if (resume) return go(true)
    raf = requestAnimationFrame(pausedPad)
  }
  function flightSummary() {
    const location = node("div","",{className:"where"})
    location.append(node("b",info.name),node("span",status.title))
    const summary = node("div","",{className:"summary"})
    summary.append(sprite("plane"),location,node("b","Score "+status.score))
    return summary
  }
  function showPause() {
    pausePanel = "pause"
    const resume = button("Resume",()=>go(true),"primary")
    const air = field("Show airflow",node("input","",{type:"checkbox",checked:airflow,onchange:e=>{
      airflow=e.target.checked
      run("airflow",{x:Number(airflow)})
    }}))
    const tools=row(button("Keyboard",()=>{
      pausePanel="keys"
      keyboardSettings(showPause)
    }))
    if (!test) tools.append(button("High scores",()=>scores(showPause)))
    modal("Paused",flightSummary(),mixer(audio),row(air,saved),keyHints(),tools,
      row(button(exitText,leave),button("Restart",confirmRestart),resume))
    resume.focus({preventScroll:true})
  }
  function failed(error) {
    pausePanel = undefined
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
      if (status.state!=="flying") { update(status); return ended() }
    }
    if (previous !== status) update(status,previous)
    raf = requestAnimationFrame(frame)
  }

  on(window,"keydown",e => {
    if (e.ctrlKey || e.metaKey || e.altKey || e.isComposing || e.defaultPrevented) return
    const action=actionFor(e.code)
    if (paused) {
      if (pausePanel==="pause" && action===16 && !e.repeat) {
        e.preventDefault()
        go(true)
      }
      if (e.code==="Space" && e.repeat) e.preventDefault()
      return
    }
    if (e.code==="Escape" || action===16) {
      e.preventDefault()
      if (!e.repeat) pause()
      return
    }
    if (action) {
      e.preventDefault()
      held.set(e.code,action)
    }
  })
  on(window,"keyup",e => held.delete(e.code))
  on(window,"blur",pause)
  on(window,"resize",clear)
  on(document,"visibilitychange",() => {if (document.hidden) pause()})
  on(window,"pagehide",pause)
  for (const type of ["contextmenu","selectstart","dragstart"]) {
    on($("flight"),type,e=>e.preventDefault())
  }
  // Touch identifiers stay with the original pad even if a thumb drifts.
  // Reconcile the full list in case Safari swallowed an earlier release.
  function syncTouches(e) {
    if (!contacts.size) return
    const active = new Set(Array.from(e.touches,t=>t.identifier))
    for (const id of contacts.keys()) {
      if (typeof id==="number" && !active.has(id)) release(id)
    }
  }
  for (const type of ["touchstart","touchend","touchcancel"]) {
    on(window,type,syncTouches,{capture:true,passive:true})
  }
  for (const type of ["pointerup","pointercancel","lostpointercapture"]) {
    on(window,type,e=>release("pointer:"+e.pointerId),{capture:true})
  }
  on($("pause"),"click",pause)
  on(screen,"click",pause)
  dialog.oncancel = e => {
    e.preventDefault()
    if (pausePanel==="pause") go(true)
    else if (pausePanel==="restart") showPause()
    else if (pausePanel==="scores") returnPanel()
    else if (pausePanel==="keys") showPause()
    else leave()
  }
  for (const [side,dir,arrow] of [["left",1,"←"],["right",2,"→"]]) {
    const buttons = []
    for (const [label,action] of [["Fire",8],[arrow,dir],["Energy",16+dir]]) {
      const pad = button(label,null)
      if (action===8) pad.prepend(sprite("bands"))
      if (action>16) pad.prepend(sprite("battery"))
      pad.ariaLabel = label+" "+side
      // Cancel the native long press at touch-down, only on flight pads.
      // Do not also register the pointer event sent for the same finger.
      on(pad,"touchstart",e=>{
        if (paused) return
        e.preventDefault()
        for (const touch of e.changedTouches) {
          if (pad.contains(touch.target)) press(touch.identifier,pad,action)
        }
      },{passive:false})
      on(pad,"pointerdown",e=>{
        if (paused || e.button!==0) return
        if (e.pointerType==="touch" && "ontouchstart" in window) return
        e.preventDefault()
        pad.setPointerCapture(e.pointerId)
        press("pointer:"+e.pointerId,pad,action)
      })
      buttons.push(pad)
    }
    $(side).replaceChildren(...buttons)
  }
  begin()
}
