// Read-only checks against a PHP deployment. Preview clients don't run app.js.
import assert from "node:assert/strict"

const base=process.env.GLIDER_URL || "http://127.0.0.1:8767/"
const publicURL="https://mcchord.net/glider/"
async function get(path,type) {
  const response=await fetch(base+path)
  assert.equal(response.status,200,path)
  assert.ok(response.headers.get("content-type")?.startsWith(type),path)
  return response
}
async function head(query) {
  const html=await (await get(query,"text/html")).text()
  return html.split("</head>")[0]
}

const catalog=await (await get("houses.json","application/json")).json()
assert.ok(catalog.length)
for (const {name,id,classic,rooms} of catalog) {
  const html=await head("?house="+id)
  const image="previews/"+id+".png"
  let game="Glider PRO"
  if (classic) game="Glider 4"
  const title=(name+" · "+game).replaceAll("&","&amp;").replaceAll('"',"&quot;")
    .replaceAll("<","&lt;").replaceAll(">","&gt;")
  for (const [key,value] of Object.entries({
    "og:url":publicURL+"?house="+id,
    "og:title":title, "twitter:title":title,
    "og:image":publicURL+image, "twitter:image":publicURL+image,
    "og:image:width":1024, "og:image:height":644
  })) assert.ok(html.includes('="'+key+'" content="'+value+'"'),id+" "+key)
  assert.ok(html.includes(rooms+" rooms"),id)
  const png=await (await get(image,"image/png")).arrayBuffer()
  const view=new DataView(png)
  assert.equal(view.getUint32(16),1024,id)
  assert.equal(view.getUint32(20),644,id)
  for (const alias of [name,id.replace(/^(classic|pro)-/,"")]) {
    assert.equal(await head("?house="+encodeURIComponent(alias)),html,alias)
  }
}
const home=await head("")
assert.ok(home.includes(publicURL+"glider-share.png"))
for (const query of ["?house=","?house=not-a-house","?house[]=slumberland"]) {
  assert.equal(await head(query),home,query)
}
console.log(catalog.length,"house previews, aliases, images and fallback verified")
