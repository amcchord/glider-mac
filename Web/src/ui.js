export const $ = id => document.getElementById(id)
export function node(tag,text,props={}) {
  return Object.assign(document.createElement(tag), {textContent:text},props)
}
export function button(text,onclick,className="") {
  return node("button",text,{onclick,className})
}
export function field(name,input) {
  const label = node("label",name)
  label.append(input)
  return label
}
export function select(name,options,value,change) {
  const input = node("select","",{ariaLabel:name})
  for (const [id,label] of options) input.append(new Option(label,id))
  input.value = value
  input.onchange = () => change(input.value)
  return input
}
export function row(...nodes) {
  const element=node("div","",{className:"row"})
  element.append(...nodes)
  return element
}
export const dialog = document.querySelector("dialog")
export const close = () => dialog.close()
export function modal(title,...nodes) {
  $("modal").replaceChildren(node("h2",title,{className:"stripe",id:"dialog-title"}),...nodes)
  if (!dialog.open) dialog.showModal()
  dialog.scrollTop = 0
}
let timeout
export function notify(text) {
  const el = $("notice")
  if (dialog.open) dialog.append(el)
  else document.body.append(el)
  el.textContent = text
  el.hidden = false
  clearTimeout(timeout)
  timeout = setTimeout(() => el.hidden = true, 5000)
}
export function navigation(target, view, change) {
  const focused = [...target.children].indexOf(document.activeElement)
  const i = view.rooms.findIndex(room => room.id===view.room)
  const prev = button("‹",() => change(view.rooms[i-1].id))
  prev.disabled = !i
  prev.ariaLabel = "Previous room"
  const next = button("›",() => change(view.rooms[i+1].id))
  next.disabled = i===view.rooms.length-1
  next.ariaLabel = "Next room"
  const list = view.rooms.map((room,k) => [room.id,(k+1) + ". " + (room.name || "Untitled")])
  target.replaceChildren(prev,select("Room",list,view.room,id => change(+id)),next)
  if (focused>=0 && target.children[focused]) {
    let nextFocus = target.children[focused]
    if (nextFocus.disabled) nextFocus = target.querySelector("select")
    nextFocus.focus({preventScroll:true})
  }
}
