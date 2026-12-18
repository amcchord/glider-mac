import { $, node } from "./ui.js"
import { sprite } from "./sprites.js"

export function titleScene() {
  // The two paper planes use the source rectangles and relative speed
  // from G-IdleUtils.p. CSS clips their flight behind the title artwork.
  $("sky").append(sprite("plane"),sprite("spare"))
  for (const [icon,text,compact] of [
    ["dart","Beware the DARTS!\nFast and unforgiving…\nOut of the way!\n(worth 300 points)","Beware\nthe darts!"],
    ["battery","Pick up a battery\nto energize your\nglider.","Collect\nbatteries."],
    ["bands","Fire rubber bands\nat moving hazards.","Fire rubber\nbands."],
  ]) {
    const tip = node("div","")
    tip.append(node("p",text),node("span",compact),sprite(icon))
    $("tips").append(tip)
  }
}
