#!/usr/bin/env bash
set -euo pipefail
PROJECT_DIR="$(cd "$(dirname "$0")" && pwd)"
cd "$PROJECT_DIR"
PORT="${PORT:-3000}"
BUILD_DIR="$PROJECT_DIR/dist"
DEPLOYMENT_FILE="${RUNNER_TEMP:-/home/runner/work/_temp}/omgithub-web/deployment-output.json"
/usr/bin/time -p mkdir -p "$BUILD_DIR" "$(dirname "$DEPLOYMENT_FILE")"
if [[ -f package.json ]]; then
  if [[ -f package-lock.json ]]; then
    /usr/bin/time -p npm ci
  else
    /usr/bin/time -p npm install
  fi
  if /usr/bin/time -p node -e 'process.exit(require("./package.json").scripts?.build ? 0 : 1)'; then
    /usr/bin/time -p npm run build
  elif [[ -f index.html ]]; then
    /usr/bin/time -p cp index.html "$BUILD_DIR/index.html"
  else
    /usr/bin/time -p cp app/index.html "$BUILD_DIR/index.html"
  fi
else
  /usr/bin/time -p cp app/index.html "$BUILD_DIR/index.html"
fi
/usr/bin/time -p env PROJECT_DIR="$PROJECT_DIR" BUILD_DIR="$BUILD_DIR" DEPLOYMENT_FILE="$DEPLOYMENT_FILE" node -e 'const fs=require("node:fs");fs.writeFileSync(process.env.DEPLOYMENT_FILE,JSON.stringify({project:process.env.PROJECT_DIR,directory:process.env.BUILD_DIR},null,2)+"\n")'
/usr/bin/time -p env PORT="$PORT" BUILD_DIR="$BUILD_DIR" node <<'NODE'
const http=require('node:http'),fs=require('node:fs'),path=require('node:path');
const root=path.resolve(process.env.BUILD_DIR);
const types={'.html':'text/html; charset=utf-8','.js':'text/javascript; charset=utf-8','.css':'text/css; charset=utf-8','.json':'application/json','.png':'image/png','.jpg':'image/jpeg','.svg':'image/svg+xml'};
http.createServer((req,res)=>{let pathname;try{pathname=decodeURIComponent(new URL(req.url,'http://localhost').pathname)}catch{res.writeHead(400).end('Bad request');return}let file=path.resolve(root,'.'+pathname);if(!file.startsWith(root+path.sep)&&file!==root){res.writeHead(403).end('Forbidden');return}try{if(fs.statSync(file).isDirectory())file=path.join(file,'index.html')}catch{}fs.readFile(file,(err,data)=>{if(err){res.writeHead(err.code==='ENOENT'?404:500,{'Content-Type':'text/plain; charset=utf-8'}).end(err.code==='ENOENT'?'Not found':'Server error');return}res.writeHead(200,{'Content-Type':types[path.extname(file)]||'application/octet-stream','Cache-Control':'no-store'}).end(data)})}).listen(Number(process.env.PORT), '0.0.0.0',()=>console.log(`Serving ${root} on port ${process.env.PORT}`));
NODE
