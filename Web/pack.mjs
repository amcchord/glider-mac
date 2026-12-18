import { readFileSync as read, writeFileSync as write, mkdirSync, readdirSync, statSync } from "node:fs"
import { fileURLToPath } from "node:url"
import { gzipSync } from "node:zlib"
import { zipSync } from "fflate"
import { build } from "esbuild"
import { chains, nameOf } from "./src/files.js"
import { runtime } from "./src/runtime.js"

process.chdir(fileURLToPath(new URL("../", import.meta.url)))
const out = "DerivedData/Web/site/"
const assets = "GliderApp/GameAssets/"
mkdirSync(out + "houses", {recursive:true})
function collect(dir, pattern) {
  const files = {}
  for (const path of readdirSync(dir, {recursive:true})) {
    if (pattern.test(path) && statSync(dir + path).isFile()) files[path] = read(dir + path)
  }
  return files
}
const game = collect(assets, /^(Images\/-?\d+\.png|Sounds\/\d+\.wav|Glider4\/(pro\/\d+\.png|images\/12[89]\.png|houses\/[^/]+\.glider4|sounds\/\d+\.wav)|Houses\/[^/]+\.glider-house\/(house.dat|bounds.json|images\/-?\d+\.png|sounds\/\d+\.wav))$/)
const catalog = []
function store(name, rooms, classic, files) {
  let id = "pro-"
  if (classic) id = "classic-"
  id += name.toLowerCase().replace(/\W+/g, "-")
  const url = "houses/" + id + ".zip"
  write(out + url, zipSync(files))
  catalog.push({id, name, rooms, classic, url})
}
for (const dir of readdirSync(assets + "Houses")) {
  if (!dir.endsWith(".glider-house") || dir === "Empty House.glider-house") continue
  const files = {}
  for (const [path, data] of Object.entries(game))
    if (path.startsWith("Houses/" + dir + "/")) files[path.slice(7)] = data
  const data = files[dir + "/house.dat"]
  let rooms = 0
  for (let i = 0; i < data.readInt16BE(864); i++)
    if (data.readInt16BE(866 + i * 348 + 54) !== -1) rooms++
  store(nameOf(dir), rooms, false, files)
}
const common = {}, classic = {}
for (const [path, bytes] of Object.entries(game)) {
  if (/^(Images|Sounds)\//.test(path)) common[path.toLowerCase()] = bytes
  if (path.startsWith("Glider4/pro/")) classic[path.replace("Glider4/pro/", "images/")] = bytes
  if (path.startsWith("Glider4/images/")) classic[path.replace("Glider4/images/", "images/-")] = bytes
}
const api = await runtime(await WebAssembly.compile(read("DerivedData/Web/glider.wasm")), () => 0)
for (const [id, list] of Object.entries(api("sounds")))
  for (const sound of list) classic["sounds/" + (1000 + sound) + ".wav"] = game["Glider4/sounds/" + id + ".wav"]
classic["g4music.wav"] = game["Glider4/sounds/1029.wav"]
classic["g4bass.wav"] = game["Glider4/sounds/1030.wav"]
for (const paths of chains(game)) {
  const rooms = paths.reduce((n, path) => n + game[path].readInt16BE(2), 0)
  store(nameOf(paths[0]), rooms, true, Object.fromEntries(paths.map(path => [path.slice(15), game[path]])))
}
write(out + "houses.json", JSON.stringify(catalog))
write(out + "art.zip", zipSync(common))
write(out + "classic.zip", zipSync(classic))
// Keep the original Glider 4 object sheet and mask available to the
// menus, including when a PRO link skips the classic house archive.
for (const id of [128,129]) write(out + id + ".png",game["Glider4/images/"+id+".png"])
const webArt=collect("Web/art/",/^(140|141|210|glider-share|glider-icon)\.png$/)
for (const [name,bytes] of Object.entries(webArt)) write(out+name,bytes)
write(out + "engine.gz", gzipSync(read("DerivedData/Web/glider.wasm"), {level:9}))
console.log(catalog.length, "houses /", catalog.reduce((n,v) => n + v.rooms, 0), "rooms")
await build({absWorkingDir:process.cwd(),entryPoints:["Web/src/app.js"],bundle:true,minify:true,outfile:out+"app.js",legalComments:"inline"})
for (const file of ["index.html","style.css","scores.php"]) write(out+file,read("Web/"+file))

// Publish the corresponding source, not a copy of the development tree.
const source = {}
source["Web/scores.php"] = read("Web/scores.php")
function include(dir,pattern) {
  for (const [path,bytes] of Object.entries(collect(dir,pattern))) source[dir+path] = bytes
}
include("Web/",/^(Bridge\/\w+\.swift|(src|tests)\/[\w.-]+\.js|build\.sh|check(-scores)?\.mjs|pack\.mjs|index\.html|style\.css|package(-lock)?\.json|playwright\.config\.js|README\.md)$/)
for (const file of readdirSync("Web/src")) {
  if (file.endsWith(".js") && !source["Web/src/"+file]) throw Error("Missing source file: "+file)
}
include("GliderApp/Sources/",/^(Engine\/(?!PixelMap|SpriteStore)\w+|Editor\/EditorModel|Shared\/Glider4Bundle)\.swift$/)
include("GliderApp/Resources/Licenses/",/^Glider(PRO-GPLv2\.md|4-MIT\.txt)$/)
for (const [name,bytes] of Object.entries(webArt)) source["Web/art/"+name]=bytes
source["GliderApp/Resources/Licenses/fflate-MIT.txt"] = read("Web/node_modules/fflate/LICENSE")
for (const [path,bytes] of Object.entries(game)) source[assets+path] = bytes
write(out+"source.zip",zipSync(source))
