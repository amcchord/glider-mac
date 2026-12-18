import { readFileSync, readdirSync } from "node:fs"
import assert from "node:assert/strict"
import { runtime } from "./src/runtime.js"
import { archive, parse, unpack } from "./src/files.js"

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
const demo = run("open",{vents:true})
assert.deepEqual(demo.openings,[false,false,true,false])
assert.equal(demo.objects.length,3)
const before = run("export")
for (const item of catalog) {
  if (!item.hidden) assert.ok(run("icon",{id:item.id}),item.name)
}
assert.ok(run("thumbnail",{id:0}))
assert.deepEqual(run("export"),before)
const east = run("room+",{x:1,y:0,connect:true,vents:true})
assert.equal(east.openings[0],true)
assert.equal(east.rooms[0].exits[2],true)
assert.equal(run("thumbnail",{id:0}),true)
const flight = run("play",{id:0})
let result = flight
for (let i=0;i<150 && result.room===0;i++) result=run("step",2)
assert.equal(result.room,1)
assert.equal(result.lives,flight.lives)
run("stop")
const third=run("room+",{x:2,y:0,connect:true})
assert.equal(third.rooms[1].exits[2],true)
assert.equal(run("undo").rooms[1].exits[2],false)
assert.equal(run("redo").rooms[2].exits[0],true)
run("undo")
run("undo")
assert.deepEqual(run("export"),before)
console.log("Palette, map, starter flight, connections and undo passed")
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

const g4 = run("open",{name:"Maple",classic:true,vents:true})
assert.ok(g4.native4 && g4.classic)
assert.equal(g4.objects.length,2)
const blank = run("export")
assert.equal(Buffer.from(blank.parts[0].data,"base64").length,13830)
for (const item of run("catalog")) {
  assert.ok(run("icon",{id:item.id}),item.name)
  const pos = run("previewAdd",{id:item.id,x:256,y:180})
  const edit = run("add",{id:item.id,x:256,y:180})
  assert.deepEqual(edit.objects.at(-1).rect,pos)
  assert.deepEqual(run("previewMove",{id:2,x:20,y:20}),run("move",{id:2,x:20,y:20}).objects[2].rect)
  run("undo")
  run("undo")
}
assert.deepEqual(run("export"),blank)
for (let i=1;i<63;i++) run("room+",{name:"Hall "+(i+1),connect:true,vents:true})
const linked = run("export")
assert.deepEqual(linked.parts.map(p=>p.name),["Maple","Maple 2"])
const buffers = linked.parts.map(p=>Buffer.from(p.data,"base64"))
const [zipName,zip] = archive({name:"Maple",partNames:linked.parts.map(p=>p.name),parts:linked.parts.map(p=>p.data)})
assert.equal(zipName,"Maple.zip")
const files=unpack(zip)
assert.deepEqual(Object.keys(files),["Maple.glider4","Maple 2.glider4"])
assert.throws(()=>parse({"Maple.glider4":files["Maple.glider4"]},"Maple"),/Maple 2/)
const unpacked=parse(Object.fromEntries(Object.entries(files).reverse()),"Maple")
assert.deepEqual(unpacked.parts,linked.parts.map(p=>p.data))
assert.deepEqual(buffers.map(b=>b.readUInt16BE(2)),[40,23])
assert.equal(buffers[0].subarray(1203,1210).toString(),"Maple 2")
assert.equal(buffers[1].subarray(1237,1242).toString(),"Maple")
const reopened = run("open",unpacked)
assert.ok(reopened.native4)
assert.equal(reopened.rooms.length,63)
assert.deepEqual(run("export"),linked)
let across = run("play",{id:39})
for (let i=0;i<190 && across.room===39;i++) across=run("step",2)
assert.equal(across.room,40)
assert.equal(across.state,"flying")
assert.equal(across.lives,4)
run("stop")
console.log("Classic tools, linked 40 + 23 room round trip and flight to room 41 passed")
let finish=run("play",{id:62})
for (let i=0;i<190 && finish.state==="flying";i++) finish=run("step",2)
assert.equal(finish.state,"won")
run("stop")
run("room",{id:39})
run("add",{id:5})
run("amount",{id:2,x:42})
run("room",{id:1})
run("room-")
assert.equal(run("room",{id:38}).objects[2].original.amount,41)
run("undo")
assert.equal(run("room",{id:39}).objects[2].original.amount,42)
run("open",{classic:true})
run("add",{id:12})
run("add",{id:13})
run("add",{id:28})
run("amount",{id:2,x:2})
assert.equal(run("delete",{id:0}).objects[1].original.amount,1)
assert.equal(run("delete",{id:0}).objects[0].original.amount,0)
for (let i=1;i<16;i++) run("add",{id:20})
const full=run("export")
assert.equal(run("add",{id:16}).error,true)
assert.equal(run("duplicate",{id:2}).error,true)
assert.deepEqual(run("export"),full)
console.log("Final exit, destination renumbering, power links and room limit passed")
