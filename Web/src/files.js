import { zipSync, unzipSync } from "fflate"

const limit = 32 * 1024 * 1024
export function checkSize(total) {
  if (total > limit) throw Error("Choose a house smaller than 32 MB, including its artwork.")
}
export function base64(bytes) {
  let text = ""
  for (let i = 0; i < bytes.length; i += 16384)
    text += String.fromCharCode(...bytes.subarray(i, i + 16384))
  return btoa(text)
}
export function decode(str) {
  return Uint8Array.from(atob(str), c => c.charCodeAt(0))
}
export function unpack(bytes) {
  let size = 0, count = 0
  return unzipSync(bytes, { filter(file) {
    checkSize(size += file.originalSize)
    if (++count > 1024 || /(^|\/)\.\.?(\/|$)|\\|^\/|__proto__/.test(file.name))
      throw Error("Invalid house archive.")
    return !/(^|\/)(__MACOSX|\.)|\/$/.test(file.name)
  } })
}
export function nameOf(path) {
  return path.split("/").pop().replace(/\.(glider4|glider-house|house|gliderhouse|dat|zip)$/i, "").trim()
}
const key = path => nameOf(path).normalize().toLowerCase()
function nextFile(bytes) {
  return new TextDecoder("macintosh").decode(bytes.subarray(1202 + 1, 1203 + Math.min(33, bytes[1202]))).trim()
}
export function isClassic(bytes) {
  return bytes.length === 13830 && bytes[0] === 1 && bytes[1] === 0
}
export function chains(files) {
  const all = new Map(), linked = new Set()
  for (const [path, bytes] of Object.entries(files)) {
    if (!isClassic(bytes)) continue
    if (all.has(key(path))) throw Error("Two files share the same name. Choose one set of rooms.")
    const next = key(nextFile(bytes))
    all.set(key(path), {path, next})
    if (next) linked.add(next)
  }
  const roots = [], visited = new Set()
  for (const root of all.keys()) {
    if (linked.has(root)) continue
    const paths = []
    let item = all.get(root)
    while (item) {
      if (visited.has(item.path)) throw Error("The linked rooms form a loop or overlap.")
      paths.push(item.path)
      visited.add(item.path)
      if (item.next && !all.has(item.next))
        throw Error("Also select “" + nextFile(files[item.path]) + "” to include the remaining rooms.")
      item = all.get(item.next)
    }
    roots.push(paths)
  }
  if (all.size !== visited.size) throw Error("The linked rooms form a loop.")
  return roots
}

export function parse(files, fallback) {
  const paths = Object.keys(files)
  const roots = chains(files)
  const data = paths.filter(f => /(^|\/)house\.dat$/i.test(f))
  if (roots.length + data.length > 1) throw Error("Open one house at a time.")
  if (roots.length) {
    const names = roots[0]
    return {name:nameOf(names[0]), parts:names.map(f => base64(files[f])), classic:true, resources:{}}
  }
  const main = data[0] || paths[0]
  if (!main || (!data.length && paths.length > 1)) throw Error("Select a house file or a ZIP containing house.dat.")
  const folder = main.slice(0, main.lastIndexOf("/") + 1)
  const resources = {}
  for (const path of paths) {
    if (!path.startsWith(folder)) continue
    const id = path.slice(folder.length).toLowerCase()
    if (/^(images\/-?\d{1,5}\.png|sounds\/\d{1,5}\.wav|bounds\.json|g4(music|bass)\.wav)$/.test(id))
      resources[id] = files[path]
  }
  const sidecar = files[folder + "glider4.json"]
  let name = nameOf(main)
  if (data.length) name = nameOf(folder.slice(0,-1)) || fallback
  const house = { name, parts:[base64(files[main])], resources, classic:!!sidecar }
  if (sidecar) house.sidecar = base64(sidecar)
  if (resources["bounds.json"]) house.bounds = JSON.parse(new TextDecoder().decode(resources["bounds.json"]))
  return house
}

export function fileStem(title) {
  return title.replace(/[^a-z0-9_ .'-]/gi, "-").replace(/^\.+/, "").trim() || "House"
}
export function archive(house) {
  const name = fileStem(house.name)
  if (house.partNames) {
    if (house.parts.length===1) return [name+".glider4",decode(house.parts[0])]
    const linked = {}
    house.parts.forEach((data,i)=>{linked[house.partNames[i]+".glider4"]=decode(data)})
    return [name+".zip",zipSync(linked)]
  }
  const files = { ...house.resources, "house.dat": decode(house.parts[0]) }
  if (house.sidecar) files["glider4.json"] = decode(house.sidecar)
  if (Object.keys(files).length === 1) return [name + ".house", files["house.dat"]]
  return [name + ".zip", zipSync({ [name + ".glider-house"]:files })]
}
