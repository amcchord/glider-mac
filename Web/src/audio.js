let context
const channels = {}
const key = "glider:levels"
export const levels = {effects:80,music:55}
try {
  const saved = JSON.parse(localStorage.getItem(key))
  for (const id of Object.keys(levels)) {
    const n = saved?.[id]
    if (Number.isInteger(n) && n>=0 && n<=100) levels[id] = n
  }
} catch { /* Storage is optional. */ }

export function setVolume(id,value) {
  levels[id] = value
  if (channels[id]) channels[id].gain.setTargetAtTime(value/100,context.currentTime,.012)
  try { localStorage.setItem(key,JSON.stringify(levels)) } catch { /* Session only. */ }
}

export function unlock() {
  if (!window.AudioContext) return
  try {
    if (!context || context.state==="closed") {
      context = new AudioContext()
      for (const [id,value] of Object.entries(levels)) {
        const gain = context.createGain()
        gain.gain.value = value/100
        gain.connect(context.destination)
        channels[id] = gain
      }
    }
    if (context.state!=="running") context.resume().catch(()=>{})
  } catch { /* Audio device unavailable. Keep the game playable. */ }
}

export function soundtrack(files, classic) {
  // Use one monotonic clock for room timing, segment timers and pause.
  // AudioContext.currentTime can stall while the output device wakes up.
  const seconds = () => performance.now()/1000
  const buffers = new Map(), active = new Set()
  const wav = id => "sounds/" + id + ".wav"
  let playing = false, enabled = false, generation = 0, track = 0
  let tune, timer, started, cursor, suspended
  function segmentKey(i) {
    if (classic) return ["g4music.wav","g4bass.wav"][Math.min(i,1)]
    return wav([2006,2005][i%2])
  }

  async function play(name,channel,offset=0,preview=false) {
    const bytes = files[name], token = generation, version = track
    if (!context || !bytes || !levels[channel]) return
    if (!buffers.has(name))
      buffers.set(name, context.decodeAudioData(bytes.slice().buffer).catch(() => null))
    const buffer = await buffers.get(name)
    if (!buffer || token!==generation || offset>=buffer.duration) return
    if (channel==="music" && version!==track) return
    if (active.size>=14 && channel==="effects") return
    const source = context.createBufferSource()
    source.buffer = buffer
    source.connect(channels[channel])
    active.add(source)
    source.onended = () => active.delete(source)
    if (channel==="music") tune = source
    if (preview) source.start(0,0,Math.min(1.4,buffer.duration))
    else source.start(0,offset)
    return source
  }
  function stopTrack() {
    track++
    clearTimeout(timer)
    if (tune && active.delete(tune)) tune.stop()
    tune = cursor = undefined
  }
  function stop() {
    playing = false
    suspended = undefined
    generation++
    stopTrack()
    for (const source of active) source.stop()
    active.clear()
  }
  async function segment(i,offset=0) {
    const version = track
    const source = await play(segmentKey(i),"music",offset)
    if (version!==track || !source) return
    const now = seconds()
    let duration = source.buffer.duration
    if (classic && i>0) duration = Math.max(14/30,46/30-(now-started)/8)
    cursor = {i,from:now-offset,next:now+duration-offset,duration:source.buffer.duration}
    timer = setTimeout(()=>segment(i+1),Math.max(0,duration-offset)*1000)
  }
  function room() {
    stopTrack()
    if (!playing || !enabled || !context || !levels.music) return
    started = seconds()
    segment(0)
  }
  function music(on) {
    enabled = on
    room()
  }
  function pause() {
    let hold
    if (cursor) {
      const now = seconds()
      hold = {i:cursor.i,elapsed:now-started,offset:now-cursor.from,wait:cursor.next-now,duration:cursor.duration}
    }
    stop()
    suspended = hold
  }
  function start(resume) {
    const hold = suspended
    stop()
    playing = true
    if (!resume) enabled = levels.music>0
    if (!resume || !hold || !enabled || !levels.music) return room()
    started = seconds()-hold.elapsed
    if (hold.offset < hold.duration) segment(hold.i,hold.offset)
    else timer = setTimeout(()=>segment(hold.i+1),Math.max(0,hold.wait)*1000)
  }
  function quietPreview() {
    if (playing) return
    const hold = suspended
    stop()
    suspended = hold
  }
  function sample(channel) {
    if (playing) return
    quietPreview()
    if (!levels[channel]) return
    unlock()
    let name = wav(1005) // Snd.ding
    if (channel==="music") name = segmentKey(0)
    play(name,channel,0,true)
  }
  return {effect(id) { if (playing) play(wav(id),"effects") },
    room,music,stop,start,pause,sample,quietPreview}
}
