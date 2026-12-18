import { $, button, close, dialog, field, modal, node, notify } from "./ui.js"

// Only catalog entries are addressable. Never derive a download path
// from user input or expose the name or UUID of a local file.
export function initialHouse(catalog) {
  const value = new URL(location.href).searchParams.get("house")?.trim().toLowerCase()
  const fallback = catalog.find(h=>h.id==="classic-the-house") || catalog[0]
  if (!value) return fallback
  const match = catalog.find(h=>h.id===value) ||
    catalog.find(h=>h.name.toLowerCase()===value || h.id.replace(/^(classic|pro)-/,"")===value)
  if (match) return match
  notify("House not found. Opening "+fallback.name+".")
  return fallback
}

export function address(info) {
  const url = new URL(location.href)
  if (info.url) url.searchParams.set("house",info.id)
  else url.searchParams.delete("house")
  if (url.href !== location.href) history.replaceState(history.state,"",url)
}

export async function copyLink(info) {
  if (!info.url) return
  const url = new URL(location.pathname,location.origin)
  url.searchParams.set("house",info.id)
  try {
    await navigator.clipboard.writeText(url.href)
    notify("Link copied: "+info.name)
  } catch {
    if ($("library").hidden || dialog.open) return
    const input = node("input","",{readOnly:true,value:url.href})
    modal("Copy link",field(info.name,input),button("Done",close,"primary"))
    input.select()
    input.onfocus = () => input.select()
  }
}
