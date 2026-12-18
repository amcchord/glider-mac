import { gunzipSync } from "fflate"
import { images, renderer } from "./canvas.js"
import { unpack, parse, nameOf, checkSize, isClassic, chains } from "./files.js"
import { runtime } from "./runtime.js"
import { soundtrack } from "./audio.js"

async function fetchBytes(path) {
  const response = await fetch(path)
  if (!response.ok) throw Error("Could not download " + path + ". Check your connection.")
  return new Uint8Array(await response.arrayBuffer())
}
async function art(path) {
  const files = unpack(await fetchBytes(path))
  return { files, sprites:await images(files) }
}
let module, base, classic
async function compile() {
  const wasm = await fetchBytes("engine.gz")
  if (wasm[0]===31) return WebAssembly.compile(gunzipSync(wasm))
  return WebAssembly.compile(wasm)
}
// Start these alongside the catalog. Share the same promises with the
// selected house; separate preload tags can double-download in WebKit.
export function warmup() {
  base ||= art("art.zip")
  module ||= compile()
  return Promise.all([module,base])
}
export async function prepare(house) {
  if (house.classic) classic ||= art("classic.zip")
  let engine,common,extra,custom
  try {
    [[engine,common],extra,custom] = await Promise.all([
      warmup(),house.classic && classic,images(house.resources)
    ])
  } catch (error) {
    // Do not cache rejected downloads; a later selection can retry.
    base = module = classic = undefined
    throw error
  }
  const sprites = new Map([...common.sprites,...extra?.sprites||[],...custom])
  const audio = soundtrack({...common.files,...extra?.files,...house.resources},house.classic)
  const screen = Object.assign(document.createElement("canvas"),{width:512,height:322,ariaLabel:"Room"})
  const preview = document.createElement("canvas")
  const run = await runtime(engine,renderer(screen,audio,sprites,preview))
  const {parts,sidecar,bounds,name,vents} = house
  const view = run("open",{parts,sidecar,bounds,name,vents,classic:house.classic})
  const resources = {...extra?.files,...house.resources}
  delete resources["images/-128.png"]
  delete resources["images/-129.png"]
  return {view,run,screen,preview,audio,resources,baseSprites:common.sprites}
}
export async function hosted(info) {
  return parse(unpack(await fetchBytes(info.url)),info.name)
}
export async function importFiles(entries,library) {
  const files = Object.create(null)
  let total = 0
  for (const [name,file] of entries) {
    if (/(^|\/)(\.|__MACOSX)/.test(name)) continue
    checkSize(total += file.size)
    if (files[name]) throw Error("Duplicate filename: " + name)
    files[name] = new Uint8Array(await file.arrayBuffer())
  }
  const [path,bytes] = Object.entries(files)[0] || []
  if (!bytes) throw Error("Choose a house file.")
  const name = nameOf(path)
  if (Object.keys(files).length===1) {
    if (bytes[0]===80 && bytes[1]===75) return parse(unpack(bytes),name)
    if (isClassic(bytes)) {
      const match = library.find(info => info.name===name && info.classic)
      if (match) {
        const bundled = unpack(await fetchBytes(match.url))
        const first = bundled[chains(bundled)[0][0]]
        if (bytes.every((b,i) => b===first[i])) return parse(bundled,name)
      }
    }
  }
  return parse(files,name)
}

async function walk(entry,path="") {
  if (entry.isFile) {
    const file = await new Promise((resolve,reject) => entry.file(resolve,reject))
    return [[path+entry.name,file]]
  }
  const reader = entry.createReader()
  const list = []
  while (true) {
    const items = await new Promise((resolve,reject) => reader.readEntries(resolve,reject))
    if (!items.length) return list
    for (const item of items) list.push(...await walk(item,path+entry.name+"/"))
  }
}
export async function dropped(data) {
  const entries = Array.from(data.items,item => item.webkitGetAsEntry?.()).filter(Boolean)
  // Safari exposes FileSystemFileEntry even for in-memory drops. Its
  // file() requires a disk path, so only walk entries for folder drops.
  if (!entries.some(e=>e.isDirectory)) return Array.from(data.files,file => [file.name,file])
  return (await Promise.all(entries.map(entry => walk(entry)))).flat()
}
