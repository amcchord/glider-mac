import { $, node } from "./ui.js"
import { bonusIcon, sprite } from "./sprites.js"

// Match the room picker, which skips empty room slots in PRO houses.
export function scoreboard({info,view,baseSprites}) {
  const roomNumbers = new Map(view.rooms.map(({id},index)=>[id,index+1]))
  $("houseName").textContent = info.name
  const counters = $("counters")
  counters.replaceChildren()
  const meters = []
  for (const [key,label,icon] of [["lives","Gliders","spare"],["energy","Energy","battery"],
      ["bands","Bands","bands"],["foil","Foil"],["stars","Stars"]]) {
    if (view.classic && key==="stars") continue
    const meter = node("span","",{className:key,role:"img",title:label})
    const caption = node("span",label,{className:"caption"})
    const number = node("b","")
    if (icon) meter.append(sprite(icon))
    else meter.append(bonusIcon(baseSprites,key))
    if (key==="energy") meter.append(bonusIcon(baseSprites,"helium"))
    meter.append(caption,number)
    counters.append(meter)
    meters.push({key,meter,label,caption,number})
  }

  return (status,previous)=>{
    if (previous?.room!==status.room || previous?.title!==status.title) {
      const number = roomNumbers.get(status.room)
      $("roomNumber").textContent = number
      $("roomNumber").ariaLabel = "Room "+number
      $("roomName").textContent = status.title || "Untitled"
    }
    if (previous?.score!==status.score) {
      const score = String(status.score)
      $("points").textContent = score
      $("points").dataset.zeros = "0".repeat(Math.max(0,6-score.length))
      $("score").ariaLabel = "Score "+score
    }
    for (const {key,meter,label,caption,number} of meters) {
      if (previous?.[key]===status[key]) continue
      let name = label, value = Math.max(0,status[key])
      const helium = key==="energy" && status.energy<0
      if (helium) {
        name = "Helium"
        value = Math.abs(status.energy)
      }
      if (caption.textContent!==name) {
        caption.textContent = name
        meter.title = name
        meter.classList.toggle("helium",helium)
      }
      if (key==="foil") meter.hidden = !value
      meter.ariaLabel = name+" "+value
      number.textContent = value
    }
  }
}
