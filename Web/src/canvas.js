const levels = [255,204,153,102,51,0], palette = []
for (const r of levels) for (const g of levels) for (const b of levels) palette.push([r,g,b])
palette.pop()
for (const channels of [[1,0,0],[0,1,0],[0,0,1],[1,1,1]])
  for (const v of [238,221,187,170,136,119,85,68,34,17]) palette.push(channels.map(c => c*v))
palette.push([0,0,0])
const colors = palette.map(c => "rgb(" + c.join(",") + ")")

function surface(width,height,willReadFrequently=false) {
  if (width > 4096 || height > 4096 || width * height > 4194304) throw Error("Image too large.")
  const canvas = document.createElement("canvas")
  canvas.width = width
  canvas.height = height
  const ctx = canvas.getContext("2d",{willReadFrequently})
  ctx.imageSmoothingEnabled = false
  return ctx
}

export async function images(resources) {
  let pixels = 0
  const map = new Map()
  await Promise.all(Object.entries(resources).map(async ([path, bytes]) => {
    if (!path.startsWith("images/")) return
    const view = new DataView(bytes.buffer,bytes.byteOffset,bytes.byteLength)
    const w = view.getUint32(16), h = view.getUint32(20)
    pixels += w*h
    if (view.getUint32(0) !== 0x89504e47 || w > 4096 || h > 4096 || pixels > 20000000)
      throw Error("Invalid or oversized artwork.")
    const image = new Image()
    image.src = URL.createObjectURL(new Blob([bytes], {type:"image/png"}))
    try {
      await image.decode()
      map.set(parseInt(path.slice(7)), image)
    } finally { URL.revokeObjectURL(image.src) }
  }))
  return map
}

export function masked(art,mask,x,y,w,h,a,b,white) {
  const ctx = surface(w,h,true)
  ctx.drawImage(art,-x,-y)
  const frame = ctx.getImageData(0,0,w,h)
  const pixels = frame.data
  let alpha = pixels
  if (mask) {
    ctx.clearRect(0,0,w,h)
    ctx.drawImage(mask,-a,-b)
    alpha = ctx.getImageData(0,0,w,h).data
  }
  for (let i=0; i<alpha.length; i+=4) {
    const sum = alpha[i]+alpha[i+1]+alpha[i+2]
    if ((white && sum === 765) || (!white && (alpha[i+3] < 128 || sum > 384))) pixels[i+3] = 0
  }
  ctx.putImageData(frame,0,0)
  return ctx
}

export function renderer(screen,audio,sprites,preview) {
  const contexts = new Map(), cache = new Map()
  let next = -1000000
  const decoder = new TextDecoder()
  const output = screen.getContext("2d")
  const tile = surface(2,2)
  tile.fillRect(0,0,1,1)
  tile.fillRect(1,1,1,1)
  const pattern = output.createPattern(tile.canvas,"repeat")
  function add(ctx) {
    contexts.set(--next,ctx)
    return next
  }
  function image(id) { return contexts.get(id)?.canvas || sprites.get(id) }
  return (buffer,op,target,id,x,y,w,h,a,b,c,d) => {
    const ctx = contexts.get(target)
    const ink = colors[id & 255]
    switch (op) {
      case 0: return add(surface(x,y))
      case 1: return image(target)?.width || 0
      case 2: return image(target)?.height || 0
      case 3: case 4: case 5: {
        const key = [op,target,id,x,y,w,h,a,b].join()
        if (cache.has(key)) return cache.get(key)
        const art = image(target)
        let mask
        if (op !== 4) {
          mask = image(id)
          if (!mask) return target
        }
        const ref = add(masked(art,mask,x,y,w||art.width,h||art.height,a,b,op===4))
        cache.set(key,ref)
        return ref
      }
      case 6: contexts.delete(target); break
      case 7:
        if (w>0 && h>0 && c>0 && d>0) ctx.drawImage(image(id),a,b,c,d,x,y,w,h)
        break
      case 8: ctx.fillStyle=ink; ctx.fillRect(x,y,w,h); break
      case 9: ctx.strokeStyle=ink; ctx.strokeRect(x+.5,y+.5,w-1,h-1); break
      case 10: case 11: case 12:
        if (w<=0 || h<=0) break
        ctx.beginPath()
        ctx.ellipse(x+w/2,y+h/2,w/2,h/2,0,0,2*Math.PI)
        if (op===11) { ctx.strokeStyle=ink; ctx.stroke() }
        else {
          ctx.fillStyle=ink
          if (op===12) ctx.fillStyle=pattern
          ctx.fill()
        }
        break
      case 13:
        ctx.save()
        ctx.translate(x,y)
        ctx.fillStyle=ctx.createPattern(image(id),"repeat")
        ctx.fillRect(0,0,w,h)
        ctx.restore()
        break
      case 14:
        ctx.beginPath()
        ctx.moveTo(x+.5,y+.5)
        ctx.lineTo(w+.5,h+.5)
        ctx.strokeStyle=ink
        ctx.stroke()
        ctx.fillStyle=ink
        ctx.fillRect(w,h,1,1)
        break
      case 15: ctx.save(); ctx.beginPath(); break
      case 16: ctx.rect(x,y,w,h); break
      case 17: ctx.clip(); break
      case 18: ctx.restore(); break
      case 19: ctx.lineTo(x,y); break
      case 20: ctx.fillStyle=pattern; ctx.fill(); break
      case 21:
        ctx.fillStyle=ink
        ctx.font=[["normal","bold"][h&1],w+"px Arial"].join(" ")
        ctx.textAlign=["left","center"][(h>>1)&1]
        ctx.fillText(decoder.decode(new Uint8Array(buffer,a,b)),x,y)
        break
      case 23: audio.effect(target); break
      case 24: return new Date().getHours()
      case 25: return new Date().getMinutes()
      case 26: return new Date().getMonth()
      case 27: output.drawImage(ctx.canvas,0,id,512,322,0,0,512,322); break
      case 28: audio.room(); break
      case 29: audio.music(!!target); break
      case 30:
        if (preview.width!==512) { preview.width=512; preview.height=322 }
        preview.getContext("2d").drawImage(ctx.canvas,0,0)
        break
    }
    return 0
  }
}
