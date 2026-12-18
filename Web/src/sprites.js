import { masked } from "./canvas.js"

// Glider 4 G-Initialize.p / DrawHeadline. The mask keeps white paper
// opaque against dark backgrounds, unlike a white color key.
const rects = {
  plane:[0,0,48,20], spare:[0,318,35,15],
  bands:[112,52,32,23], battery:[144,55,16,26],
  dart:[48,0,64,22]
}
const sheets = Promise.all(["128.png","129.png"].map(async path => {
  const image = new Image()
  image.src = path
  await image.decode()
  return image
})).catch(()=>null)
const cache = new Map()
// PRO bonus art from SrcRects.swift. Use the bundled sheets even when a
// custom house replaces the sprites used inside the room.
export function bonusIcon(sheets,name) {
  const [x,y,w,h] = {stars:[48,31,32,31],foil:[0,228,55,15],helium:[32,270,56,16]}[name]
  const icon = masked(sheets.get(4002),sheets.get(5002),x,y,w,h,x,y,false).canvas
  icon.className = "sprite "+name+"Icon"
  icon.setAttribute("aria-hidden","true")
  return icon
}

export function sprite(name) {
  const [x,y,width,height] = rects[name]
  const icon = Object.assign(document.createElement("canvas"),{width,height,className:"sprite "+name})
  icon.setAttribute("aria-hidden","true")
  sheets.then(images=>{
    if (!images) return
    if (!cache.has(name)) cache.set(name,masked(...images,x,y,width,height,x,y,false).canvas)
    icon.getContext("2d").drawImage(cache.get(name),0,0)
  })
  return icon
}
