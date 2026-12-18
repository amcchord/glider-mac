import { readFileSync, readdirSync } from "node:fs"
import assert from "node:assert/strict"
import { runtime } from "./src/runtime.js"

const assets = "GliderApp/GameAssets/"
let handle = -1000000
const run = await runtime(await WebAssembly.compile(readFileSync("DerivedData/Web/glider.wasm")),
  (_, op) => {
    if (op === 0) return handle--
    if (op === 1) return 512
    if (op === 2) return 322
    if (op >= 24 && op <= 26) return 1
    return 0
  })
const parts = (...files) => files.map(path => readFileSync(assets + path, "base64"))
const catalog = run("catalog")
assert.ok(catalog.length > 40)
const start = run("open")
assert.equal(start.rooms.length, 1)
const added = run("add", { id: catalog[0].id, x: 110, y: 255 })
assert.equal(added.objects.length, 2)
assert.equal(run("undo").objects.length, 1)
assert.equal(run("redo").objects.length, 2)
for (const file of readdirSync(assets + "Houses").filter(f => f.endsWith(".glider-house"))) {
  const data = parts("Houses/" + file + "/house.dat")
  const view = run("open", { name:file, parts:data })
  if (run("export").data !== data[0]) throw Error("Roundtrip: " + file)
  console.log(file, view.rooms.length)
}
const classic = run("open", { parts: parts("Glider4/houses/The House.glider4", "Glider4/houses/The House 2.glider4") })
assert.ok(classic.classic && classic.rooms.length > 40)
const saved = run("export")
assert.deepEqual(run("open", { parts:[saved.data], sidecar:saved.sidecar }).rooms, classic.rooms)
console.log(run("play"))
for (let i = 0; i < 12; i++) run("step", 2)
const checkpoint = run("save")
run("stop")
assert.equal(run("play", {checkpoint}).room, checkpoint.room)
// Keep the outgoing room number beside its name during the time bonus.
let arrival
for (let i = 0; i < 180; i++) {
  const s = run("step",2)
  assert.equal(classic.rooms[s.room].name,s.title)
  if (s.room !== checkpoint.room) {
    arrival = s
    break
  }
}
assert.equal(arrival?.room,1)
console.log("Round trips, undo/redo and resume passed")
