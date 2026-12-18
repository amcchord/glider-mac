import { button, close, dialog, field, modal, node, row, select } from "./ui.js"
import { sprite } from "./sprites.js"

async function request(id,body) {
  const controller=new AbortController()
  const timer=setTimeout(()=>controller.abort(),6000)
  try {
    const options={cache:"no-store",signal:controller.signal,credentials:"omit",referrerPolicy:"no-referrer"}
    if (body) Object.assign(options,{method:"POST",headers:{"Content-Type":"application/json"},body:JSON.stringify(body)})
    const response=await fetch("scores.php?house="+encodeURIComponent(id),options)
    const data=await response.json()
    if (!response.ok) throw Object.assign(Error("Scores unavailable"),{reason:data.error})
    return data
  } finally { clearTimeout(timer) }
}

// No file names, checkpoints, scores or names are sent when play starts.
export function startTicket(info,prior) {
  const flight={}
  if (prior && Date.now()-Number(prior.split(".")[0])*1000<29*86400000) {
    flight.value=prior
    flight.ready=Promise.resolve(prior)
  } else {
    flight.ready=request(info.id,{action:"start"}).then(data=>flight.value=data.ticket).catch(()=>null)
  }
  return flight
}

function entries(scores,global,rank) {
  if (!scores.length) {
    if (global) return node("p","No one has posted a score for this house yet.")
    return node("p","No scores for this house in this browser yet.")
  }
  const list=node("ol","",{className:"scores",ariaLabel:"High scores"})
  scores.forEach((s,i)=>{
    const entry=node("li","")
    let name=s.title, date=new Date(s.date), detail=""
    if (global) {
      name=s.name
      date=new Date(s.played*1000)
      detail="Room "+s.room+" · "
    }
    const who=node("span","")
    who.append(node("strong",name),node("small",detail+date.toLocaleDateString()))
    entry.append(node("span",String(i+1),{className:"place"}),who,node("b",s.points.toLocaleString()))
    if (i===rank-1) entry.setAttribute("aria-current","true")
    list.append(entry)
  })
  return list
}

export function leaderboard(session,back,posted) {
  const {info,catalog,progress}=session
  const hosted=catalog.includes(info)
  const body=node("div","",{className:"boardList",ariaLive:"polite"})
  const title=node("h3",info.name)
  title.prepend(sprite("plane"))
  const online=button("Global top 25",()=>show(true))
  const local=button("This browser",()=>show(false))
  const picker=select("High scores for",catalog.map(h=>[h.id,h.name]),info.id,()=>show(true))
  let version=0
  async function show(global,result) {
    const requestID=++version
    local.setAttribute("aria-pressed",!global)
    online.setAttribute("aria-pressed",global)
    title.hidden=global
    picker.hidden=!global
    body.scrollTop=0
    if (!global) return body.replaceChildren(entries(progress.scores || [],false))
    body.replaceChildren(node("p","Loading scores…"))
    try {
      const data=result || await request(picker.value)
      if (requestID!==version || !body.isConnected) return
      body.replaceChildren(entries(data.scores,true,data.rank))
      const current=body.querySelector("[aria-current]")
      if (current) current.scrollIntoView({block:"nearest"})
    } catch {
      if (requestID===version) body.replaceChildren(node("p","Global scores are unavailable."),
        button("Try again",()=>show(true)))
    }
  }
  const nodes=[title]
  if (hosted) {
    const tabs=row(online,local)
    tabs.classList.add("boardTabs")
    nodes.push(tabs,picker)
  }
  let done=button("Done",close,"primary")
  if (back) done=button("Back",back,"primary")
  modal("High scores",...nodes,body,done)
  show(hosted,posted)
}

// This section lives inside the normal end panel. The player can leave or
// try again even if the network is offline; only Post score publishes a name.
export function scoreOffer(session,flight,points,room,showBoard) {
  const section=node("section","",{className:"scoreOffer",ariaLive:"polite"})
  const id=session.info.id
  const skip=()=>{section.hidden=true}
  async function check() {
    section.replaceChildren(node("small","Checking the global top 25…"))
    try {
      const {scores}=await request(id)
      const rank=1+scores.filter(s=>s.points>=points).length
      if (rank>25) {
        section.replaceChildren(node("small","Top 25 cutoff: "+scores[24].points.toLocaleString()+" points."))
        return
      }
      let ticket=await flight.ready
      if (!ticket) {
        flight=startTicket(session.info)
        ticket=await flight.ready
      }
      if (!ticket) throw Error()
      prompt(rank,ticket)
    } catch {
      section.replaceChildren(node("small","Global scores are unavailable."),button("Check again",check))
    }
  }
  function prompt(rank,ticket) {
    const name=node("input","",{type:"text",maxLength:20,placeholder:"1–20 characters",autocomplete:"off",
      autocapitalize:"words",spellcheck:false,enterKeyHint:"done"})
    const post=button("Post score",submit,"primary")
    const decline=button("Skip",skip)
    const message=node("small","Your name, score and room will be public.")
    const label=field("Display name",name)
    async function submit() {
      if (post.disabled) return
      const value=name.value.trim()
      if (!/^[\p{L}\p{N}][\p{L}\p{N}\p{M} ._'’\-]{0,19}$/u.test(value)) {
        message.textContent="Start with a letter or number. Use up to 20 characters."
        return name.focus()
      }
      post.disabled=name.disabled=decline.disabled=true
      message.textContent="Posting…"
      try {
        const result=await request(id,{action:"post",ticket,name:value,points,room})
        section.replaceChildren(node("h3","Posted · #"+result.rank+" worldwide"))
        if (section.isConnected && dialog.open) showBoard(result)
      } catch (error) {
        if (error.reason==="cutoff") {
          section.replaceChildren(node("small","Another score moved you out of the top 25."))
          return
        }
        if (error.reason==="flight") {
          section.replaceChildren(node("small","This flight can no longer be posted."))
          return
        }
        message.textContent="Couldn’t post. Try again."
        if (error.reason==="limit") message.textContent="Please wait a minute and try again."
        post.disabled=name.disabled=decline.disabled=false
      }
    }
    name.onkeydown=e=>{if (e.key==="Enter" && !e.isComposing && !e.repeat) submit()}
    section.replaceChildren(node("h3","Global top 25 · #"+rank),label,message,row(decline,post))
  }
  check()
  return section
}
