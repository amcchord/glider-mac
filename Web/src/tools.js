import {button} from "./ui.js"

// Small line icons for editor actions. Keep the accessible button names
// when narrow windows only have space for the glyph.
const paths = {
  back:"M20 12H4m7-7-7 7 7 7",
  undo:"M9 4 3 10l6 6M3 10h11a6 6 0 0 1 6 6v3",
  redo:"M15 4l6 6-6 6m6-6H10a6 6 0 0 0-6 6v3",
  download:"M12 3v12m-5-5 5 5 5-5M4 15v5h16v-5",
  play:"M6 3v18l14-9Z",
  map:"m3 6 6-3 6 3 6-3v15l-6 3-6-3-6 3Zm6-3v15m6-12v15",
  expand:"M4 10V4h6m4 0h6v6m0 4v6h-6m-4 0H4v-6",
  center:"M12 2v5m0 10v5M2 12h5m10 0h5M4 12a8 8 0 1 0 16 0 8 8 0 1 0-16 0",
  plus:"M4 12h16M12 4v16", minus:"M4 12h16",
  fit:"M8 3H3v5m13-5h5v5M3 16v5h5m8 0h5v-5M7 8h10v8H7Z",
  house:"M2 11 12 3l10 8m-17-2v12h5v-7h4v7h5V9",
  room:"M3 4h18v16H3ZM3 16l5-4 5 4 3-2 5 3M13 9a2 2 0 1 0 4 0 2 2 0 1 0-4 0",
  object:"M4 3v17l5-5 4 7 4-2-4-7h7Z",
  duplicate:"M9 9h12v12H9ZM5 15H3V3h12v2",
  remove:"M3 6h18M9 6V3h6v3m-10 0 1 15h12l1-15m-9 4v7m4-7v7",
  add:"M3 3h7v7H3ZM14 3h7v7h-7ZM3 14h7v7H3ZM14 17.5h7m-3.5-3.5v7"
}

export function icon(key) {
  const ns="http://www.w3.org/2000/svg"
  const svg=document.createElementNS(ns,"svg")
  svg.setAttribute("viewBox","0 0 24 24")
  svg.setAttribute("aria-hidden","true")
  const line=document.createElementNS(ns,"path")
  line.setAttribute("d",paths[key])
  svg.append(line)
  return svg
}

export function tool(key,name,action,compact=false) {
  const el=button(name,action,"tool")
  el.title=name
  if (compact) {
    el.textContent=""
    el.ariaLabel=name
    el.classList.add("iconOnly")
  }
  el.prepend(icon(key))
  return el
}
