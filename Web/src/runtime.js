import { instantiate } from "./wasi.js"

export async function runtime(module, draw) {
  let reply
  const encoder = new TextEncoder(), decoder = new TextDecoder()
  const api = await instantiate(module, (buffer, op, ptr, len, ...args) => {
    if (op !== 22) return draw(buffer, op, ptr, len, ...args)
    reply = JSON.parse(decoder.decode(new Uint8Array(buffer, ptr, len)))
    return 0
  })
  return (op, args = {}) => {
    reply = null
    if (op === "step") api.step(args)
    else {
      const input = encoder.encode(JSON.stringify({ ...args, op }))
      const address = api.reserve(input.length)
      new Uint8Array(api.memory.buffer, address, input.length).set(input)
      api.perform()
    }
    if (reply?.failure) throw Error(reply.failure)
    return reply
  }
}
