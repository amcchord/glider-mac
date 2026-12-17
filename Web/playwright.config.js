import { defineConfig } from "@playwright/test"

export default defineConfig({
  testDir:"tests", workers:2, timeout:60000,
  use:{baseURL:process.env.GLIDER_URL || "http://127.0.0.1:8767/",screenshot:"only-on-failure"},
  projects:[
    {name:"desktop",use:{browserName:"chromium",viewport:{width:1280,height:800}}},
    {name:"phone",use:{browserName:"webkit",viewport:{width:390,height:844},hasTouch:true,isMobile:true}},
    {name:"tablet",use:{browserName:"webkit",viewport:{width:1024,height:768},hasTouch:true,isMobile:true}}
  ]
})
