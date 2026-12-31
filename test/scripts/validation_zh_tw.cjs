// Chrome's own UI can be English while the requested site locale is zh-TW.
const { chromium } = require("playwright-core")
const assert = require("node:assert/strict")
;(async () => {
  const browser = await chromium.launch({channel:"chrome"})
  try {
    const page = await browser.newPage({locale:"zh-TW",serviceWorkers:"block"})
    await page.route("**/*", r => new URL(r.request().url()).origin==="http://localhost:4098" && r.request().method()==="GET" ? r.continue() : r.abort())
    await page.goto("http://localhost:4098/login",{waitUntil:"domcontentloaded"})
    const results = await page.evaluate(async () => {
      const messages=[]
      document.addEventListener("invalid", e=>messages.push(e.target.validationMessage),true)
      const required = Array.from(document.querySelectorAll("input:required")).find(el=>el.checkVisibility()&&!el.value)
      if(!required) throw Error("Missing test field")
      required.reportValidity()
      await new Promise(resolve=>setTimeout(resolve,100))
      const field=document.createElement("input")
      document.body.append(field)
      field.type="email"
      field.value="invalid"
      field.reportValidity()
      field.value="test@example.org"
      field.dispatchEvent(new Event("input",{bubbles:true}))
      const restored=field.validity.valid
      field.type="number"
      field.max="10"
      field.value="11"
      field.checkValidity()
      await new Promise(resolve=>setTimeout(resolve,100))
      field.value="4"
      const valid=field.validity.valid
      field.setCustomValidity("專用訊息")
      field.checkValidity()
      field.remove()
      return {messages, restored, valid}
    })
    console.log(results)
    assert.deepEqual(results,{messages:["請填寫這個欄位。","請確認輸入的格式是否正確。","輸入的值超過上限。","專用訊息"],restored:true,valid:true})
  } finally { await browser.close() }
})()
