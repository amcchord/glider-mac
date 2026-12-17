let context
export function unlock() {
  if (!window.AudioContext) return
  context ||= new AudioContext()
  context.resume().catch(() => {})
}

export function soundtrack(files, classic) {
  const buffers = new Map(), active = new Set()
  let tune, enabled, muted, generation = 0, started = 0
  const wav = id => "sounds/" + id + ".wav"
  async function play(key, music = false) {
    const bytes = files[key], token = generation
    if (!context || !bytes || muted || active.size > 14) return
    if (!buffers.has(key))
      buffers.set(key, context.decodeAudioData(bytes.slice().buffer).catch(() => null))
    const buffer = await buffers.get(key)
    if (!buffer || token !== generation) return
    const source = context.createBufferSource()
    source.buffer = buffer
    source.connect(context.destination)
    active.add(source)
    source.onended = () => active.delete(source)
    if (music) tune = source
    source.start()
    return source
  }
  function stop() {
    generation++
    for (const source of active) source.stop()
    active.clear()
  }
  async function room() {
    if (!enabled || !context || muted) return
    const token = ++generation
    tune?.stop()
    started = context.currentTime
    async function segment(i) {
      if (token !== generation) return
      let key = wav([2006,2005][i%2])
      if (classic) key = ["g4music.wav","g4bass.wav"][Math.min(i,1)]
      const source = await play(key,true)
      if (!source) return
      let duration = source.buffer.duration
      if (classic && i > 0) duration = Math.max(14/30, 46/30 - (context.currentTime-started)/8)
      setTimeout(() => segment(i+1),duration*1000)
    }
    segment(0)
  }
  function music(on) {
    enabled = on
    generation++
    tune?.stop()
    if (enabled) room()
  }
  return { effect:id => play(wav(id)), room, music, stop,
    start(sound, score) { muted = !sound; music(score) } }
}
