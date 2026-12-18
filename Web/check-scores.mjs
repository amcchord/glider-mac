// Run only against a new, private database and loopback PHP process.
import assert from "node:assert/strict"
import { spawn, execFileSync } from "node:child_process"
import { mkdtempSync } from "node:fs"
import { resolve } from "node:path"
import { createServer } from "node:net"
import { once } from "node:events"
import { setTimeout as wait } from "node:timers/promises"
import { webkit } from "@playwright/test"

const root=resolve("DerivedData/Web/site")
const folder=mkdtempSync(resolve("DerivedData/Web/score-test-"))
const env={...process.env,GLIDER_SCORE_DB:folder+"/scores.sqlite"}
const php=(...args)=>execFileSync("php",args,{env})
php(root+"/scores.php","init")
const reservation=createServer().listen(0,"127.0.0.1")
await once(reservation,"listening")
const address="127.0.0.1:"+reservation.address().port
await new Promise(done=>reservation.close(done))
const host=spawn("php",["-S",address,"-t",root],{env,stdio:"ignore"})
const url="http://"+address+"/"
const first="classic-the-house", other="pro-slumberland"

async function api(house,body,status=200,headers={}) {
  const options={headers:{"Content-Type":"application/json",...headers}}
  if (body) Object.assign(options,{method:"POST",body:JSON.stringify(body)})
  const response=await fetch(url+"scores.php?house="+house,options)
  const result=await response.json()
  assert.equal(response.status,status,JSON.stringify(result))
  return result
}
async function postData(house,points,name) {
  const {ticket}=await api(house,{action:"start"})
  return {action:"post",ticket,name,room:1,points}
}
async function checkAPI() {
  await api("private-house",null,404)
  const entry=await postData(other,120,"Pilot")
  await api(first,entry,403)
  await api(other,entry,403,{"Sec-Fetch-Site":"cross-site"})
  await api(other,entry,403,{"Content-Type":"text/plain"})
  for (const changes of [{name:" "},{name:"<script>"},{name:"x".repeat(21)},{room:999},{points:0},{points:1.2},{points:"500"}]) {
    await api(other,{...entry,...changes},400)
  }
  assert.deepEqual((await api(other)).scores,[])
  // Fill the first 24 spots without sending any test traffic to production.
  php("-r",`$db=new PDO("sqlite:".getenv("GLIDER_SCORE_DB"));
    $insert=$db->prepare("INSERT INTO scores(house,flight,name,points,room,played) VALUES (?,?,?,?,?,?)");
    for($i=1;$i<=24;$i++) $insert->execute(["pro-slumberland","fixture".$i,"Pilot ".$i,200+$i,$i,time()]);`)
  const ranked=await api(other,entry)
  assert.equal(ranked.rank,25)
  assert.equal(ranked.scores.length,25)
  assert.equal(ranked.scores[24].name,"Pilot")
  assert.deepEqual(await api(other,entry),ranked)
  // A nonce beginning in 1e9 must not turn the timestamp into scientific notation.
  const fixedTicket=age=>php("-r",`$db=new PDO("sqlite:".getenv("GLIDER_SCORE_DB"));
    $key=$db->query("SELECT secret FROM settings")->fetchColumn();
    $nonce=(time()-(int)$argv[1]).".1e9".str_repeat("a",29);
    echo $nonce.".".hash_hmac("sha256","pro-slumberland:".$nonce,$key);`,String(age)).toString()
  await api(other,{...entry,ticket:fixedTicket(0)},409)
  await api(other,{...entry,ticket:fixedTicket(31*86400)},403)
  await api(other,await postData(other,120,"Another"),409)
  const high=await api(other,await postData(other,9999,"Renée"))
  assert.equal(high.rank,1)
  assert.equal(high.scores[0].name,"Renée")
  assert.equal(high.scores.length,25)
  assert.equal(high.scores.at(-1).points,201)
  assert.deepEqual((await api(first)).scores,[])
  console.log("Top 25, cutoff ties, duplicate requests, validation and house isolation passed")
}

async function checkGame() {
  const browser=await webkit.launch()
  try {
    const page=await browser.newPage({isMobile:true,hasTouch:true,viewport:{width:390,height:844}})
    page.setDefaultTimeout(15000)
    await page.addInitScript(()=>{
      // Run the same fixed steps with less wall time between frames.
      const frame=window.requestAnimationFrame.bind(window)
      window.requestAnimationFrame=fn=>frame(t=>fn(t*8))
    })
    await page.goto(url)
    await page.click("#play")
    await page.keyboard.down("ArrowRight")
    await page.waitForFunction(()=>Number(document.getElementById("points").textContent)>0)
    await page.keyboard.up("ArrowRight")
    const input=page.getByLabel("Display name")
    await input.waitFor()
    assert.deepEqual((await api(first)).scores,[])
    await input.fill("Test Pilot")
    await page.getByRole("button",{name:"Post score"}).click()
    await page.locator(".scores li[aria-current]").waitFor()
    const reader=await browser.newPage()
    await reader.goto(url)
    await reader.waitForSelector("#preview canvas")
    await reader.click("#scores")
    await reader.locator(".scores li").getByText("Test Pilot").waitFor()
    await reader.getByLabel("High scores for").selectOption(other)
    await reader.locator(".scores li").nth(24).waitFor()
    await reader.getByRole("button",{name:"This browser"}).click()
    await reader.getByText(/No scores for this house/).waitFor()
    await reader.close()
    await page.getByRole("button",{name:"Back"}).click()
    await page.getByRole("button",{name:"Retry this room"}).click()
    await page.getByText("Out of gliders").waitFor()
    assert.equal(await page.locator(".scoreOffer").count(),0)
    assert.equal((await api(first)).scores.length,1)
    console.log("Game over, opt-in score, second browser, board picker and practice retry passed")
  } finally { await browser.close() }
}

try {
  for (let attempts=0;attempts<50;attempts++) {
    try { await fetch(url);break }
    catch { await wait(50) }
  }
  await checkAPI()
  await checkGame()
} finally { host.kill() }
