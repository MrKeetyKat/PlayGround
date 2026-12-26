#!/usr/bin/env bash
set -euo pipefail
: "${CAPTURE_URL:?Set CAPTURE_URL to the exact preview URL}"
: "${CAPTURE_DIR:?Set CAPTURE_DIR to an output directory}"
/usr/bin/time -p mkdir -p "$CAPTURE_DIR"
/usr/bin/time -p node <<'NODE'
const fs=require('node:fs');
const path=require('node:path');
const {createRequire}=require('node:module');
const runtime=path.join(process.env.HOME,'.local/share/omgithub-playwright');
const requireFromRuntime=createRequire(path.join(runtime,'package.json'));
const {chromium}=requireFromRuntime('playwright');
const url=process.env.CAPTURE_URL,output=process.env.CAPTURE_DIR;
let browser;
const temporary=error=>Object.assign(error,{exitCode:75});
(async()=>{
  let config={};
  try{config=JSON.parse(fs.readFileSync(path.join(runtime,process.platform==='darwin'?'metal.json':'linux.json'),'utf8'));}
  catch(error){throw temporary(new Error(`Browser configuration unavailable: ${error.message}`));}
  if(process.platform==='linux'&&!process.env.DISPLAY){try{process.env.DISPLAY=':'+fs.readFileSync(path.join(runtime,'display'),'utf8').trim();}catch(error){throw temporary(new Error(`Browser display unavailable: ${error.message}`));}}
  try{browser=await chromium.launch({...config.browser?.launchOptions,timeout:30000});}
  catch(error){throw temporary(new Error(`Could not launch capture browser: ${error.message}`));}
  for(const [name,width,height] of [['desktop',1280,900],['mobile',390,844]]){
    let page;
    try{page=await browser.newPage({viewport:{width,height}});}catch(error){throw temporary(error);}
    const pageErrors=[];
    page.on('pageerror',error=>pageErrors.push(error.message));
    let response;
    try{response=await page.goto(url,{waitUntil:'load',timeout:45000});}
    catch(error){await page.close().catch(()=>{});throw temporary(new Error(`Navigation failed for ${url}: ${error.message}`));}
    if(!response||!response.ok()){
      const status=response?.status();await page.close().catch(()=>{});
      if(!response||[408,429,500,502,503,504].includes(status))throw temporary(new Error(`Temporary navigation failure: HTTP ${status||'unavailable'}`));
      throw new Error(`Preview returned HTTP ${status}`);
    }
    try{
      await page.locator('body').waitFor({state:'visible',timeout:15000});
      await page.locator('#board .tile').first().waitFor({state:'visible',timeout:15000});
      await page.waitForFunction(()=>document.querySelectorAll('#board .tile').length===100&&document.querySelector('#turn')?.textContent.includes('50'),null,{timeout:15000});
      if(pageErrors.length)throw new Error(`Page rendering error: ${pageErrors.join('; ')}`);
      await page.screenshot({path:path.join(output,`final-${name}.png`),fullPage:true,timeout:30000});
      console.log(`Captured ${name} view (${width}×${height}) from ${url}`);
    }catch(error){await page.close().catch(()=>{});if(error.name==='TimeoutError')throw new Error(`Game content did not render correctly: ${error.message}`);throw error;}
    await page.close();
  }
})().catch(error=>{console.error(error);process.exitCode=error.exitCode||1;}).finally(async()=>{if(browser)await browser.close().catch(error=>{console.error(error);process.exitCode||=75;});});
NODE
