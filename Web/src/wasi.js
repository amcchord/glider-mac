// The engine has no files, sockets, or environment in the browser.
export async function instantiate(module, draw) {
  let api
  const data = () => new DataView(api.memory.buffer)
  const sizes = (a, b) => {
    data().setUint32(a, 0, true)
    data().setUint32(b, 0, true)
    return 0
  }
  const wasi = {
    args_get: () => 0, args_sizes_get: sizes,
    environ_get: () => 0, environ_sizes_get: sizes,
    clock_time_get(id, precision, out) {
      let ms = Date.now()
      if (id) ms = performance.now()
      data().setBigUint64(out, BigInt(Math.floor(ms * 1e6)), true)
      return 0
    },
    random_get(ptr, count) {
      for (let k = 0; k < count; k += 65536) {
        crypto.getRandomValues(new Uint8Array(api.memory.buffer, ptr + k, Math.min(65536, count - k)))
      }
      return 0
    },
    fd_write(fd, ptr, count, written) {
      let length = 0
      for (let i = 0; i < count; i++, ptr += 8) {
        const size = data().getUint32(ptr + 4, true)
        const bytes = new Uint8Array(api.memory.buffer, data().getUint32(ptr, true), size)
        console.warn(new TextDecoder().decode(bytes))
        length += size
      }
      data().setUint32(written, length, true)
      return 0
    },
    proc_exit(code) { throw Error("Glider stopped (" + code + ")") }
  }
  for (const item of WebAssembly.Module.imports(module)) {
    if (item.module === "wasi_snapshot_preview1" && !wasi[item.name]) wasi[item.name] = () => 8
  }
  const instance = await WebAssembly.instantiate(module, {
    glider: { draw: (...args) => draw(api.memory.buffer, ...args) },
    wasi_snapshot_preview1: wasi
  })
  api = instance.exports
  api._initialize()
  return api
}
