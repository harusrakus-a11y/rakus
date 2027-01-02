#!/bin/bash
# install-telco-web.sh
# Pasang Telco Profile Editor (app) terus kat VPS ni sebagai website statik,
# supaya app boleh fetch terus ke /_telco_api tanpa kena sekatan CSP artifact Claude.
set -e

WEBROOT="/var/www/telco-editor"
NGINX_CONF="/etc/nginx/conf.d/xray.conf"

if [ ! -f "$NGINX_CONF" ]; then
  echo "RALAT: $NGINX_CONF tak jumpa. VPS ni install guna rakus script ke?"
  exit 1
fi

echo "1) Tulis fail app..."
mkdir -p "$WEBROOT"

cat > "$WEBROOT/index.html" <<'TELCOWEBHTML_EOF'
<!DOCTYPE html>
<html lang="ms">
<head>
<meta charset="UTF-8">
<meta name="viewport" content="width=device-width, initial-scale=1.0">
<meta name="theme-color" content="#0f1115">
<link rel="manifest" href="manifest.json">
<link rel="apple-touch-icon" href="icon-192.png">
<title>Telco Profile Editor</title>
<style>
  :root{
    --bg:#0f1115; --panel:#171a21; --panel2:#1e222b; --border:#2a2f3a;
    --text:#e6e8ec; --muted:#8b93a3; --accent:#5eead4; --accent2:#60a5fa;
    --danger:#f87171; --mono:'SFMono-Regular',Consolas,'Liberation Mono',Menlo,monospace;
  }
  *{box-sizing:border-box;}
  body{
    margin:0; background:var(--bg); color:var(--text);
    font-family:-apple-system,BlinkMacSystemFont,"Segoe UI",Roboto,Helvetica,Arial,sans-serif;
    padding:16px 14px 80px; line-height:1.4;
  }
  h1{font-size:18px; margin:0 0 4px;}
  .sub{color:var(--muted); font-size:13px; margin:0 0 18px;}
  .card{
    background:var(--panel); border:1px solid var(--border); border-radius:12px;
    padding:14px; margin-bottom:14px;
  }
  .card h2{font-size:13px; text-transform:uppercase; letter-spacing:.04em; color:var(--muted); margin:0 0 10px; font-weight:600;}
  .row2{display:grid; grid-template-columns:1fr 1fr; gap:10px;}
  label{display:block; font-size:12px; color:var(--muted); margin-bottom:4px;}
  input, select, textarea{
    width:100%; background:var(--panel2); border:1px solid var(--border); color:var(--text);
    border-radius:8px; padding:9px 10px; font-size:14px; font-family:inherit;
  }
  input:focus, select:focus, textarea:focus{outline:none; border-color:var(--accent2);}
  .field{margin-bottom:10px;}
  .profile{
    background:var(--panel2); border:1px solid var(--border); border-radius:10px;
    padding:12px; margin-bottom:12px; position:relative;
  }
  .profile-head{display:flex; align-items:center; justify-content:space-between; margin-bottom:8px;}
  .profile-head input.name{
    font-weight:600; font-size:14px; background:transparent; border:none; padding:2px 0;
    width:auto; flex:1;
  }
  .grid3{display:grid; grid-template-columns:1fr 1fr; gap:8px;}
  .grid3 .full{grid-column:1/-1;}
  .linkbox{
    margin-top:8px; background:#0b0d11; border:1px solid var(--border); border-radius:8px;
    padding:8px; font-family:var(--mono); font-size:11.5px; color:var(--accent);
    word-break:break-all; position:relative;
  }
  button{
    font-family:inherit; font-size:13px; font-weight:600; border:none; border-radius:8px;
    padding:9px 12px; cursor:pointer;
  }
  .btn-primary{background:var(--accent2); color:#0b1220;}
  .btn-ghost{background:var(--panel2); color:var(--text); border:1px solid var(--border);}
  .btn-danger{background:transparent; color:var(--danger); border:1px solid rgba(248,113,113,.35); padding:5px 9px; font-size:12px;}
  .btn-danger:disabled{opacity:.35; cursor:not-allowed;}
  .btn-copy{background:var(--panel); color:var(--accent); border:1px solid var(--border); padding:5px 9px; font-size:11px;}
  .btn-sm{padding:6px 10px; font-size:12px;}
  .row-actions{display:flex; gap:8px; margin-top:4px; flex-wrap:wrap;}
  .toolbar{display:flex; gap:8px; flex-wrap:wrap; margin:14px 0;}
  .type-badge{
    display:inline-block; font-size:10px; padding:2px 7px; border-radius:99px;
    background:rgba(94,234,212,.12); color:var(--accent); margin-left:8px; vertical-align:middle; white-space:nowrap;
  }
  .kind-badge{
    display:inline-block; font-size:10px; padding:2px 7px; border-radius:99px;
    background:rgba(96,165,250,.14); color:var(--accent2); margin-left:8px; vertical-align:middle; white-space:nowrap;
  }
  pre{
    white-space:pre-wrap; word-break:break-all; background:#0b0d11; border:1px solid var(--border);
    border-radius:8px; padding:10px; font-family:var(--mono); font-size:11.5px; color:#d7dbe3;
    max-height:340px; overflow:auto; margin:8px 0 0;
  }
  .hint{font-size:11.5px; color:var(--muted); margin-top:6px;}
  .toast{
    position:fixed; left:50%; bottom:22px; transform:translateX(-50%) translateY(20px);
    background:#1e2530; color:var(--text); padding:9px 16px; border-radius:99px;
    font-size:13px; border:1px solid var(--border); opacity:0; transition:all .2s ease; pointer-events:none;
  }
  .toast.show{opacity:1; transform:translateX(-50%) translateY(0);}
  .hidden{display:none !important;}
  .vps-head{display:flex; align-items:center; gap:8px; margin-bottom:10px;}
  .vps-head select{flex:1;}
  details{margin-top:10px;}
  summary{cursor:pointer; font-size:12.5px; color:var(--accent2); outline:none;}
  .profile.excluded{opacity:.45;}
  .incl{width:auto; margin-right:8px; accent-color:var(--accent);}
  .uuid-row{display:flex; gap:8px;}
  .uuid-row input{flex:1;}
  .uuid-row button{white-space:nowrap;}
  .uuid-row input[readonly]{opacity:.65;}
</style>
</head>
<body>

<h1>Telco Profile Editor</h1>
<p class="sub">Urus senarai telco (celcom/digi/yes/dll) untuk banyak VPS. Tiap VPS simpan edit sendiri - push terus ke VPS tu, atau update baseline GitHub untuk VPS baru akan datang.</p>

<button class="btn-ghost btn-sm hidden" id="btn-install" onclick="installApp()" style="margin-bottom:12px">📲 Install jadi App</button>

<div class="card">
  <h2>VPS</h2>
  <div class="vps-head">
    <select id="vps-select" onchange="selectItem(this.value)"></select>
    <button class="btn-danger" id="btn-del-vps" onclick="deleteActiveVps()">Padam</button>
  </div>
  <div class="toolbar" style="margin:0 0 10px">
    <button class="btn-ghost btn-sm" onclick="showAddVps()">+ Tambah VPS</button>
  </div>

  <div id="add-vps-box" class="hidden">
    <div class="row2">
      <div class="field">
        <label>Label VPS</label>
        <input id="new-label" placeholder="cth: 217, rakus, serverw">
      </div>
      <div class="field">
        <label>Domain VPS</label>
        <input id="new-domain" placeholder="cth: tc.sayaecem.my.id">
      </div>
    </div>
    <div class="field">
      <label>Mula dari</label>
      <select id="new-seed">
        <option value="baseline">Salin dari Baseline (Recommended)</option>
        <option value="blank">Kosong</option>
      </select>
    </div>
    <div class="row-actions">
      <button class="btn-primary btn-sm" onclick="confirmAddVps()">Tambah</button>
      <button class="btn-ghost btn-sm" onclick="hideAddVps()">Batal</button>
    </div>
  </div>

  <div class="row2" id="active-meta" style="margin-top:10px">
    <div class="field">
      <label id="domain-label">Domain VPS (untuk preview link)</label>
      <input id="g-domain">
    </div>
    <div class="field">
      <label>UUID / ID</label>
      <select id="g-uuid-mode" onchange="setUuidMode(this.value)" style="margin-bottom:6px">
        <option value="auto">Auto - jana rawak</option>
        <option value="custom">Custom - taip sendiri</option>
      </select>
      <div class="uuid-row">
        <input id="g-uuid">
        <button class="btn-ghost btn-sm" id="btn-jana-uuid" onclick="randomizeUuid()">🎲 Jana</button>
      </div>
    </div>
  </div>
  <div class="field">
    <label>Prefix remark (#prefix-namaprofil)</label>
    <input id="g-prefix">
  </div>

  <div id="vps-api-box" class="hidden">
    <h2 style="margin-top:14px">Akaun Sebenar di VPS (tanpa terminal)</h2>
    <div class="field">
      <label>API Endpoint</label>
      <input id="api-endpoint" placeholder="https://domain-vps/_telco_api">
    </div>
    <div class="field">
      <label>Token</label>
      <input id="api-token" type="password" placeholder="token dari install-telco-api.sh">
    </div>
    <div class="row-actions" style="margin-bottom:10px">
      <button class="btn-ghost btn-sm" onclick="testConnection()">🔌 Test Sambungan</button>
    </div>
    <div class="row2">
      <div class="field">
        <label>Nama Akaun (user)</label>
        <div class="uuid-row">
          <input id="acct-user">
          <button class="btn-ghost btn-sm" onclick="randomizeAcctUser()">🎲</button>
        </div>
      </div>
      <div class="field">
        <label>Tempoh (hari)</label>
        <input id="acct-days" type="number" min="1" max="3650">
      </div>
    </div>
    <div class="row-actions">
      <button class="btn-primary btn-sm" onclick="createAccountOnVps()">➕ Buat Akaun Sebenar</button>
    </div>
    <p class="hint">UUID guna yang kat atas. Lepas siap, akaun terus live di VPS - link telco boleh guna terus.</p>
  </div>

  <details>
    <summary>Import teks telco.conf sedia ada (paste, ganti semua profil VPS ni)</summary>
    <div class="field" style="margin-top:8px">
      <textarea id="import-text" rows="5" placeholder="paste kandungan telco.conf (format: nama|address|host|path|port[|jenis])"></textarea>
    </div>
    <div class="row-actions">
      <button class="btn-ghost btn-sm" onclick="doImport()">Import (ganti profil VPS ni)</button>
    </div>
  </details>
</div>

<div class="toolbar" style="margin-top:0">
  <button class="btn-ghost btn-sm" onclick="setAllInclude(true)">☑ Semua</button>
  <button class="btn-ghost btn-sm" onclick="setAllInclude(false)">☐ Tiada</button>
  <button class="btn-primary btn-sm" onclick="copySelectedLinks()">📋 Copy Link Dipilih</button>
</div>
<p class="hint" style="margin:-6px 0 10px">Untick profil yang tak nak keluar (cth: nak hantar "yes" &amp; "celcom" je kat customer). Untick tak padam profil - cuma tak masuk bila copy/jana akaun.</p>

<div id="profiles"></div>

<div class="toolbar">
  <button class="btn-primary" onclick="addProfile()">+ Tambah Profil</button>
  <button class="btn-ghost" onclick="toggleExport()">Export / Jana telco.conf</button>
</div>

<div class="card hidden" id="export-box">
  <h2>telco.conf (copy, paste ganti kandungan fail)</h2>
  <pre id="conf-output"></pre>
  <div class="row-actions">
    <button class="btn-copy btn-sm" onclick="copyText('conf-output')">Copy fail</button>
  </div>

  <h2 style="margin-top:16px" id="push-title">Arahan push</h2>
  <pre id="push-output"></pre>
  <div class="row-actions">
    <button class="btn-copy btn-sm" onclick="copyText('push-output')">Copy command</button>
  </div>
  <p class="hint" id="push-hint"></p>
</div>

<div class="toast" id="toast"></div>

<script>
const HEADER = [
"# nama|alamat|host|path|port[|jenis]   (jenis kosong = ws, atau httpupgrade)",
"# {domain} = domain VPS (ditukar automatik oleh script kat VPS). Nama tanpa ruang, guna sengkang.",
"# address/host guna {domain} untuk domain VPS sendiri; selainnya ditulis literal.",
"# jenis httpupgrade: path ditulis sebijik (request mentah), [host] = token host sebenar."
];

const BASELINE_PROFILES = [
  {name:"celcom",   address:"{domain}",                         host:"mcmc-my.metricelltestcloud.com", path:"/vless", port:"80", type:"ws", include:true},
  {name:"digi",     address:"104.18.21.212",                    host:"{domain}",                        path:"/vless", port:"80", type:"ws", include:true},
  {name:"maxis-viu",address:"help.viu.com.{domain}",            host:"help.viu.com",                    path:"/vless", port:"80", type:"ws", include:true},
  {name:"maxis-cmgo",address:"104.16.160.145",                  host:"cfcdn.viu.com.{domain}",          path:"/vless", port:"80", type:"ws", include:true},
  {name:"yes",      address:"104.17.147.22",                    host:"{domain}",                        path:"/vless", port:"80", type:"ws", include:true},
  {name:"tonewow",  address:"172.66.169.187",                   host:"{domain}",                        path:"/vless", port:"80", type:"ws", include:true},
  {name:"eastle",   address:"104.18.20.212",                    host:"{domain}",
    path:"POST /cdn-cgi/trace HTTP/1.1[crlf]Host: mcmc-my.metricelltestcloud.com[crlf][crlf][split]CF-RAY /vlessntls HTTP/1.1[crlf]Host: [host][crlf]Upgrade: websocket[crlf][crlf]",
    port:"80", type:"httpupgrade", include:true},
  {name:"umo-",     address:"www.speedtest.net",                host:"speedtest.net.{domain}",          path:"/",      port:"80", type:"ws", include:true},
];

function randomUuid(){
  if(typeof crypto !== "undefined" && crypto.randomUUID) return crypto.randomUUID();
  return 'xxxxxxxx-xxxx-4xxx-yxxx-xxxxxxxxxxxx'.replace(/[xy]/g, c=>{
    const r = Math.random()*16|0, v = c==='x' ? r : (r&0x3|0x8);
    return v.toString(16);
  });
}

const STORE_KEY = "telco-editor-state-v2";

let state = null;

function defaultState(){
  return {
    activeId: "baseline",
    items: [
      { id:"baseline", kind:"baseline", label:"Baseline (template GitHub)", domain:"contoh-vps.sayaecem.my.id", uuid:"trial-shit", prefix:"trial", profiles: BASELINE_PROFILES.map(p=>({...p})) },
      { id:"vps-sglsw", kind:"vps", label:"sglsw", domain:"sglsw.sayaecem.my.id", uuid:"trial-shit", prefix:"trial", profiles: BASELINE_PROFILES.map(p=>({...p})) },
    ]
  };
}

function loadState(){
  try{
    const saved = localStorage.getItem(STORE_KEY);
    if(saved){
      const s = JSON.parse(saved);
      if(s && Array.isArray(s.items) && s.items.length){
        state = s;
        return;
      }
    }
  }catch(e){}
  state = defaultState();
}

function saveState(){
  try{ localStorage.setItem(STORE_KEY, JSON.stringify(state)); }catch(e){}
}

function activeItem(){
  return state.items.find(it => it.id === state.activeId) || state.items[0];
}

function subDomain(val, domain){
  return (val || "").split("{domain}").join(domain);
}

function buildLink(p, item){
  const domain = item.domain.trim() || "domain";
  const uuid = item.uuid.trim() || "uuid";
  const prefix = item.prefix.trim() || "trial";

  const address = subDomain(p.address, domain);
  const host = subDomain(p.host, domain);
  const remark = `${prefix}-${p.name}`;

  const encPath = encodeURIComponent(p.path || "/");
  const encHost = encodeURIComponent(host);

  let q = `encryption=none&type=${p.type}&host=${encHost}&headerType=none&path=${encPath}`;
  if(p.type === "httpupgrade"){
    q = `path=${encPath}&security=none&encryption=none&host=${encHost}&type=httpupgrade`;
  }
  return `vless://${encodeURIComponent(uuid)}@${address}:${p.port}?${q}#${encodeURIComponent(remark)}`;
}

function populateVpsSelect(){
  const sel = document.getElementById("vps-select");
  sel.innerHTML = "";
  state.items.forEach(it=>{
    const opt = document.createElement("option");
    opt.value = it.id;
    opt.textContent = it.kind === "baseline" ? `📦 ${it.label}` : `🖥 ${it.label} (${it.domain || "?"})`;
    sel.appendChild(opt);
  });
  sel.value = state.activeId;
}

function render(){
  populateVpsSelect();
  const item = activeItem();
  document.getElementById("btn-del-vps").disabled = item.kind === "baseline";
  document.getElementById("domain-label").textContent = item.kind === "baseline"
    ? "Domain contoh (untuk preview link sahaja - fail baseline kekal {domain})"
    : "Domain VPS (untuk preview link)";
  document.getElementById("g-domain").value = item.domain || "";
  document.getElementById("g-uuid").value = item.uuid || "";
  document.getElementById("g-prefix").value = item.prefix || "";
  const uuidMode = item.uuidMode || "custom";
  document.getElementById("g-uuid-mode").value = uuidMode;
  document.getElementById("g-uuid").readOnly = (uuidMode === "auto");
  document.getElementById("btn-jana-uuid").classList.toggle("hidden", uuidMode !== "auto");

  document.getElementById("vps-api-box").classList.toggle("hidden", item.kind !== "vps");
  if(item.kind === "vps"){
    document.getElementById("api-endpoint").value = item.apiEndpoint || "";
    document.getElementById("api-token").value = item.apiToken || "";
    document.getElementById("acct-user").value = item.acctUser || "";
    document.getElementById("acct-days").value = item.acctDays || 30;
  }

  const root = document.getElementById("profiles");
  root.innerHTML = "";
  item.profiles.forEach((p, i) => {
    const div = document.createElement("div");
    div.className = "profile" + (p.include === false ? " excluded" : "");
    div.innerHTML = `
      <div class="profile-head">
        <input type="checkbox" class="incl" ${p.include !== false ? "checked" : ""} onchange="updateField(${i},'include',this.checked)" title="Masuk dalam output?">
        <input class="name" value="${escAttr(p.name)}" onchange="updateField(${i},'name',this.value)">
        <span class="type-badge">${p.type}</span>
      </div>
      <div class="grid3">
        <div class="field full">
          <label>Address</label>
          <input value="${escAttr(p.address)}" onchange="updateField(${i},'address',this.value)">
        </div>
        <div class="field full">
          <label>Host</label>
          <input value="${escAttr(p.host)}" onchange="updateField(${i},'host',this.value)">
        </div>
        <div class="field full">
          <label>Path ${p.type==='httpupgrade' ? '(raw request)' : ''}</label>
          <textarea rows="${p.type==='httpupgrade' ? 3 : 1}" onchange="updateField(${i},'path',this.value)">${escHtml(p.path)}</textarea>
        </div>
        <div class="field">
          <label>Port</label>
          <input value="${escAttr(p.port)}" onchange="updateField(${i},'port',this.value)">
        </div>
        <div class="field">
          <label>Jenis</label>
          <select onchange="updateField(${i},'type',this.value)">
            <option value="ws" ${p.type==='ws'?'selected':''}>ws</option>
            <option value="httpupgrade" ${p.type==='httpupgrade'?'selected':''}>httpupgrade</option>
          </select>
        </div>
      </div>
      <div class="linkbox" id="link-${i}"></div>
      <div class="row-actions">
        <button class="btn-copy btn-sm" onclick="copyLink(${i})">Copy link</button>
        <button class="btn-danger" onclick="removeProfile(${i})">Padam</button>
      </div>
    `;
    root.appendChild(div);
  });
  refreshLinks();
  document.getElementById("export-box").classList.add("hidden");
}

function refreshLinks(){
  const item = activeItem();
  item.profiles.forEach((p,i)=>{
    const el = document.getElementById(`link-${i}`);
    if(el) el.textContent = buildLink(p, item);
  });
}

function selectItem(id){
  state.activeId = id;
  saveState();
  render();
}

function updateField(i, key, val){
  const item = activeItem();
  item.profiles[i][key] = val;
  saveState();
  if(key === 'type' || key === 'include'){ render(); return; }
  refreshLinks();
}

function addProfile(){
  const item = activeItem();
  item.profiles.push({name:"profil-baru", address:"{domain}", host:"{domain}", path:"/vless", port:"80", type:"ws", include:true});
  saveState();
  render();
}

function setAllInclude(val){
  const item = activeItem();
  item.profiles.forEach(p => p.include = val);
  saveState();
  render();
}

function copySelectedLinks(){
  const item = activeItem();
  const chosen = item.profiles.filter(p => p.include !== false);
  if(!chosen.length){ showToast("Takde profil dipilih"); return; }
  const text = chosen.map(p => `${p.name}:\n${buildLink(p, item)}`).join("\n\n");
  doCopy(text);
}

function randomizeUuid(){
  const item = activeItem();
  const id = randomUuid();
  item.uuid = id;
  document.getElementById("g-uuid").value = id;
  saveState();
  refreshLinks();
  showToast("UUID baru dijana");
}

function setUuidMode(mode){
  const item = activeItem();
  item.uuidMode = mode;
  if(mode === "auto"){
    randomizeUuid();
  } else {
    saveState();
  }
  render();
}

function removeProfile(i){
  const item = activeItem();
  item.profiles.splice(i,1);
  saveState();
  render();
}

function showAddVps(){ document.getElementById("add-vps-box").classList.remove("hidden"); }
function hideAddVps(){
  document.getElementById("add-vps-box").classList.add("hidden");
  document.getElementById("new-label").value = "";
  document.getElementById("new-domain").value = "";
}

function confirmAddVps(){
  const label = document.getElementById("new-label").value.trim();
  const domain = document.getElementById("new-domain").value.trim();
  const seed = document.getElementById("new-seed").value;
  if(!label){ showToast("Letak label VPS dulu"); return; }
  const id = "vps-" + label.toLowerCase().replace(/[^a-z0-9]+/g,"-").replace(/(^-|-$)/g,"") + "-" + Date.now().toString(36).slice(-4);
  const profiles = seed === "baseline"
    ? (state.items.find(it=>it.kind==="baseline").profiles.map(p=>({...p})))
    : [];
  state.items.push({ id, kind:"vps", label, domain: domain || "", uuid: randomUuid(), uuidMode:"auto", prefix:"trial", profiles,
    apiEndpoint: domain ? `https://${domain}/_telco_api` : "", apiToken:"", acctUser:"", acctDays:30 });
  state.activeId = id;
  saveState();
  hideAddVps();
  render();
  showToast("VPS ditambah");
}

function deleteActiveVps(){
  const item = activeItem();
  if(item.kind === "baseline") return;
  state.items = state.items.filter(it => it.id !== item.id);
  state.activeId = state.items[0].id;
  saveState();
  render();
  showToast("VPS dipadam");
}

function doImport(){
  const raw = document.getElementById("import-text").value;
  const lines = raw.split("\n");
  const parsed = [];
  lines.forEach(line=>{
    line = line.replace(/\r$/,"");
    if(!line.trim() || line.trim().startsWith("#")) return;
    const parts = line.split("|");
    if(parts.length < 5) return;
    const [name, address, host, path, port, type] = parts;
    parsed.push({ name: name.trim(), address, host, path, port: (port||"80").trim(), type: (type||"ws").trim(), include:true });
  });
  if(!parsed.length){ showToast("Tak jumpa baris sah untuk import"); return; }
  const item = activeItem();
  item.profiles = parsed;
  saveState();
  document.getElementById("import-text").value = "";
  render();
  showToast(`${parsed.length} profil diimport`);
}

function escAttr(s){ return (s||"").replace(/&/g,"&amp;").replace(/"/g,"&quot;"); }
function escHtml(s){ return (s||"").replace(/&/g,"&amp;").replace(/</g,"&lt;"); }

function buildConfText(item){
  const lines = [...HEADER];
  item.profiles.forEach(p=>{
    const typeSuffix = p.type === "httpupgrade" ? `|${p.port}|httpupgrade` : `|${p.port}`;
    lines.push(`${p.name}|${p.address}|${p.host}|${p.path}${typeSuffix}`);
  });
  return lines.join("\n") + "\n";
}

function buildGithubPushScript(conf){
  return `#!/bin/bash
set -e
cd ~/rakus || { echo "RALAT: ~/rakus tak jumpa"; exit 1; }
git pull --ff-only

cat > menu/telco.conf <<'TELCOEOF'
${conf}TELCOEOF

git add menu/telco.conf
git commit -m "update: telco.conf baseline (edit melalui Telco Profile Editor)"
git push

echo
echo "=== git log origin/main (confirm push) ==="
git log origin/main --oneline -3 2>/dev/null || true
`;
}

function buildVpsPushScript(conf){
  return `cat > /etc/xray/telco.conf <<'TELCOEOF'
${conf}TELCOEOF
echo "telco.conf VPS ni dah update - terpakai terus (tak payah restart xray)."
`;
}

function toggleExport(){
  const box = document.getElementById("export-box");
  const item = activeItem();
  const willOpen = box.classList.contains("hidden");
  if(!willOpen){ box.classList.add("hidden"); return; }
  box.classList.remove("hidden");
  const conf = buildConfText(item);
  document.getElementById("conf-output").textContent = conf;
  if(item.kind === "baseline"){
    document.getElementById("push-title").textContent = "Arahan Termux (update baseline GitHub)";
    document.getElementById("push-output").textContent = buildGithubPushScript(conf);
    document.getElementById("push-hint").textContent = "Paste dalam Termux (folder ~/rakus). Ni jadi template untuk VPS BARU sahaja - VPS sedia ada tak terjejas.";
  } else {
    document.getElementById("push-title").textContent = `Arahan SSH (push terus ke VPS "${item.label}")`;
    document.getElementById("push-output").textContent = buildVpsPushScript(conf);
    document.getElementById("push-hint").textContent = "Paste dalam SSH terminal VPS ni terus. Tulis /etc/xray/telco.conf sahaja - tak sentuh GitHub.";
  }
}

function copyText(elId){
  doCopy(document.getElementById(elId).textContent);
}

function copyLink(i){
  doCopy(buildLink(activeItem().profiles[i], activeItem()));
}

function doCopy(text){
  const fallback = () => {
    const ta = document.createElement("textarea");
    ta.value = text; ta.style.position = "fixed"; ta.style.opacity = "0";
    document.body.appendChild(ta); ta.focus(); ta.select();
    try{ document.execCommand("copy"); }catch(e){}
    document.body.removeChild(ta);
  };
  try{
    if(navigator.clipboard && navigator.clipboard.writeText){
      navigator.clipboard.writeText(text).catch(fallback);
    } else {
      fallback();
    }
  }catch(e){ fallback(); }
  showToast("Disalin");
}

function showToast(msg){
  const t = document.getElementById("toast");
  t.textContent = msg;
  t.classList.add("show");
  setTimeout(()=>t.classList.remove("show"), 1400);
}

["g-domain","g-uuid","g-prefix"].forEach(id=>{
  document.getElementById(id).addEventListener("input", (e)=>{
    const item = activeItem();
    const key = id === "g-domain" ? "domain" : id === "g-uuid" ? "uuid" : "prefix";
    item[key] = e.target.value;
    saveState();
    refreshLinks();
  });
});

const API_FIELD_MAP = {"api-endpoint":"apiEndpoint", "api-token":"apiToken", "acct-user":"acctUser", "acct-days":"acctDays"};
Object.keys(API_FIELD_MAP).forEach(id=>{
  document.getElementById(id).addEventListener("input", (e)=>{
    const item = activeItem();
    item[API_FIELD_MAP[id]] = e.target.value;
    saveState();
  });
});

function randomizeAcctUser(){
  const item = activeItem();
  const base = (item.prefix || "trial").toLowerCase().replace(/[^a-z0-9_.-]+/g, "-");
  const suffix = Math.random().toString(36).slice(2, 7);
  const user = `${base}-${suffix}`;
  item.acctUser = user;
  document.getElementById("acct-user").value = user;
  saveState();
}

async function testConnection(){
  const item = activeItem();
  const endpoint = (item.apiEndpoint || "").trim();
  if(!endpoint){ showToast("Letak API Endpoint dulu"); return; }
  try{
    const res = await fetch(endpoint, { method: "GET" });
    if(res.ok){
      const data = await res.json().catch(()=>({}));
      showToast(data.ok ? "Sambungan OK ✓" : "Respond tak dijangka");
    } else {
      showToast(`Gagal (HTTP ${res.status})`);
    }
  }catch(e){
    showToast("Tak boleh sambung - cek endpoint/VPS online ke tak");
  }
}

async function createAccountOnVps(){
  const item = activeItem();
  const endpoint = (item.apiEndpoint || "").trim();
  const token = (item.apiToken || "").trim();
  const user = (item.acctUser || "").trim();
  const days = parseInt(item.acctDays, 10) || 30;
  const uuid = (item.uuid || "").trim();

  if(!endpoint || !token){ showToast("Letak API Endpoint & Token dulu"); return; }
  if(!user){ showToast("Letak nama akaun (user) dulu"); return; }
  if(!uuid){ showToast("Letak UUID dulu"); return; }

  try{
    const res = await fetch(endpoint, {
      method: "POST",
      headers: { "Content-Type": "application/json", "X-Telco-Token": token },
      body: JSON.stringify({ user, uuid, days }),
    });
    const data = await res.json().catch(()=>({}));
    if(res.ok && data.ok){
      showToast(`Akaun dicipta - sah sampai ${data.exp}`);
    } else {
      showToast(`Gagal: ${data.error || ("HTTP " + res.status)}`);
    }
  }catch(e){
    showToast("Tak boleh sambung ke VPS - cek endpoint/token/VPS online ke tak");
  }
}

let deferredInstallPrompt = null;
window.addEventListener("beforeinstallprompt", (e) => {
  e.preventDefault();
  deferredInstallPrompt = e;
  document.getElementById("btn-install").classList.remove("hidden");
});
function installApp(){
  if(!deferredInstallPrompt) return;
  deferredInstallPrompt.prompt();
  deferredInstallPrompt.userChoice.finally(() => {
    deferredInstallPrompt = null;
    document.getElementById("btn-install").classList.add("hidden");
  });
}
if("serviceWorker" in navigator){
  window.addEventListener("load", () => {
    navigator.serviceWorker.register("sw.js").catch(() => {});
  });
}

loadState();
render();
</script>
</body>
</html>

TELCOWEBHTML_EOF

cat > "$WEBROOT/manifest.json" <<'TELCOWEBMANIFEST_EOF'
{
  "name": "Telco Profile Editor",
  "short_name": "Telco Editor",
  "description": "Edit profil telco VLESS untuk banyak VPS",
  "start_url": "./index.html",
  "scope": "./",
  "display": "standalone",
  "background_color": "#0f1115",
  "theme_color": "#0f1115",
  "icons": [
    { "src": "icon-192.png", "sizes": "192x192", "type": "image/png", "purpose": "any maskable" },
    { "src": "icon-512.png", "sizes": "512x512", "type": "image/png", "purpose": "any maskable" }
  ]
}

TELCOWEBMANIFEST_EOF

cat > "$WEBROOT/sw.js" <<'TELCOWEBSW_EOF'
const CACHE = "telco-editor-v1";
const CORE = ["./", "./index.html", "./manifest.json", "./icon-192.png", "./icon-512.png"];

self.addEventListener("install", (e) => {
  e.waitUntil(
    caches.open(CACHE).then((c) => c.addAll(CORE)).catch(() => {})
  );
  self.skipWaiting();
});

self.addEventListener("activate", (e) => {
  e.waitUntil(self.clients.claim());
});

self.addEventListener("fetch", (e) => {
  if (e.request.method !== "GET") return;
  e.respondWith(
    fetch(e.request)
      .then((res) => {
        const copy = res.clone();
        caches.open(CACHE).then((c) => c.put(e.request, copy)).catch(() => {});
        return res;
      })
      .catch(() => caches.match(e.request))
  );
});

TELCOWEBSW_EOF

echo "iVBORw0KGgoAAAANSUhEUgAAAMAAAADACAIAAADdvvtQAAAEJklEQVR4Xu3cMYocRxiG4VmjXCiQb2AEBqcGBw6UKFWsA1iZMl/CoBMIX0L4AAqUOXAkBLqCAx/ABmPMwrAws9M989VfVTv9PLFGmqp++6/uFdLN4ydPd3Cpry79IPxPQEQERERARAREREBEBEREQEQERERARAREREBEBEREQEQERERARAREREBEBEREQEQERERARB5Fny728suH4j/hwXj/7Pmc3/Vmtn8XJppFU8U0S0C6ucAMJQ0OSDdNDCxp5EO0eloZuJNjJtDABV+3/qNoQEDr6+m/HdOadtO6BrRmF0SzaKpt7BfQ4rKlc5ZJ9rNTQKdXK52LDd/YHgGdWKR0mhi4w+Wv8QPXth0n7sPFky5UO4Hu+/YGT5H+G144gfovhvvuzLo5VBjQUWZPtc47XBXQ0eQ7r22zju5z0RAqCUg9w3VrqCQgtqN9QMbPJPoMocYBqWcqHRpqHBBbUx6QN6+xqve/ZUBFL4o01/BKtQzoUHX+rFF6FWoD4uo1C+hwKpaGz1kOr0WrU6xZQGyTgIgIiEibgDwAza/oMahNQGyWgIgIiIiAiAiIiICICIiIgIhM/b+0rvHtz6+/+enVml85p3///ue3717M+d3WMIGICIiIgIgIiIiAiAiIiICICIiIgIgIiIiAiAiIyIP/y9TPb999fvsu2oPd7usfv//h11/O/U3++uPTx1dvzv3UlTGBiAiIiICICIiIgIgIiIiAiAiIiICICIiIgIgIiIiAiAiIiICICIiIgIgIiIiAiAiIiICICIiIgIgIiIiAiAiIiICICIiIgIgIiIiAiAiIiICICIiIgIgIiIiAiAiIiICICIiIgIgIiIiAiAiIiICICIiIgIgIiIiAiAiIiICICIiIgIgIiIiAiAiIyKPo09fiz4+/v3/2/FpW05UJRERARAREREBEBEREQEQERERARAREpE1Ahz/GffnlQ/S9aO3wijT54XubgNgsAREREJFmAXkMmlnRA9Bu1y4gtqnZBDrKu9gMSq9Cy4CavBbSQcMr1TIgQ2hCpePHMxCpxhPo6Gysvgm4z9Gdb3h+lUwgDU2iQz0lAbEpjY+wW4bQcH3GT+EE0tBA3eopDOisxzoa6vzKUnKEnTjIdrveK9yU++pp++Z1183jJ09Lt/jEDVG3qg0atc+FE+j0HDKKGhpVz25XP4FunT6YjaKLDd/Y8iNsb/HhTkZnmWQ/+wW0OIcWjzzWjPPO29g1oPXr77wL81ucN3udB/mAgFaOIi7QuZ5+D9FHrb+rWNQ/nVvlr/EnjFrz9Rm4k2OOsEOm0QUGdrM3S0B7Slo0QzfzBnSXmPamiuau6SYQD8vIh2iugICICIiIgIgIiIiAiAiIiICICIiIgIgIiIiAiAiIiICICIiIgIgIiIiAiAiIiICICIjIf2AB94nzb69cAAAAAElFTkSuQmCC" | base64 -d > "$WEBROOT/icon-192.png"
echo "iVBORw0KGgoAAAANSUhEUgAAAgAAAAIACAIAAAB7GkOtAAAMjElEQVR4Xu3cMY6kRxmA4TFyblnCZ3BIRuKIE3AC38GEHIGMO5AjkZE5ckICKSkxh0D2IntZ1rvTVdXdf9X7PPlK29P1fe9f3aP55LPPv3gBoOcXvZcMwPcEACBKAACiBAAgSgAAogQAIEoAAKIEACBKAACiBAAgSgAAogQAIEoAAKIEACBKAACiBAAgSgAAogQAIEoAAKIEACBKAACiBAAgSgAAogQAIEoAAKIEACBKAACiBAAgSgAAogQAIEoAAKIEACBKAACiBAAgSgAAogQAIEoAAKIEACBKAACiBAAgSgAAogQAIEoAAKIEACBKAACiBAAgSgAAogQAIEoAAKIEACBKAACiBAAgSgAAogQAIEoAAKIEACBKAACiBAAgSgAAogQAIOrT6Ove1m//+e22/3cS/vLlbxKv8wiffPb5F0e8kAPZ9RxDFa5JAC7ExidCDy5CAJ7M0idODJ5IAJ7D3od3KMHjCcBD2fvwUUrwMALwIFY/3EQGHkAA7sveh0lKcD8CcC9WPywkA/cgAOtZ/XAnMrCWAKxk9cMDyMAqArCG1Q8PJgPzBGCW1Q9PJAMz/DXQKbY/PJcZnOEGMMixg0txFRggADez+uGyZOAmPgK6je0PV2ZCb+IGcIOLnC3POFyWGdmLALzKs461Xc8BjM9lCcDHPfj4WvoczDRdigB8xMPOq71Pism6AgH4WY85oPY+cQbtiQTg/e59KO19eIehezwBeI+7HkSrHz7A9D2SADzuMcTqh1e6XwaM4dsE4H/c6dg5czDAPN6bAPzkHqfN6odJBvN+BOC/lh8yqx8WMqH3IADfW3u2rH64E6O6lj8G50jBNtY+Xa3NyY7qN4CFJ2Dt0QQ+wOQukb4BOEOwqYXPWwv3wHa6AVj4ri88i8ArLZy7hdtgL9GPgFa93wuPIDDGOA/r3gDm2f5wBSZxWDEAS54XnDm4jiXzuGQz7CUXgCXv8ZLTBiy0ZCqX7IeNtAKw5N1dcs6A5ZbM5pItsYtWAOYtOWHAnZjQm4QCMB92Zwuub35O53fFLioBmH9H508V8Bjz0zq/MbaQCMD8ezl/noBHmp/Z+b1xfYkATJo/ScDjmdyPOj8Akxl3hmBfk/M7uT2u7/wAzJg8PcDTmeIPODwAMwF3buAMM7M8s0Ou7+QAnP3OAY9x8CY5OQAzZh4ZgKsx0e91bABmou2swHlm5npmn1zZsQEYNnNKgCsz3e84MwCn5hp4liO3ypkBGOYBAc5mxt92YACGQ+1kQMHwpA/vlss6MAAAvMZpARhO9PBDAbCd4Xkf3jDXdFoAAHilowIwHOfhxwFgU8NTP7xnLuioAADwegIw/iAAbG34EnCMcwJw0r0MuLJjts05ARjjEQDK4hvgkAAcE2RgC2fsnEMCMCYef+Cl/S1gOgAAZScEYOwu5vEfeGNsG4xtnks5IQAADBAAgKjtAzB2Cxu78QGnGtsJY/vnOrYPAABjBAAgqhiAsbsecLbgZtg7ALt/AAfsbusttHcAABiWC0Dwlge8Um0/5AIAwBsCABC1cQC2/u4FOMa+u2jjAAyofcAH3Cq1JVoBAOBHAgAQJQAAUQIAECUAAFG7BmDf37sCzrPpRto1AANSv90FDOvsilAAAHibAABECQBAlAAARAkAQJQAAEQJAECUAABECQBAlAAARAkAQJQAAEQJAECUAABECQBAlAAARH0afd384Ks//fGXv/6VH0bZd1//7t9/+0f5J1DmBgAQJQAAUQIAECUAAFECABAlAABRAgAQJQAAUQIAECUAAFECABAlAABRAgAQJQAAUQIAECUAAFECABAlAABRAgAQJQAAUQIAECUAAFECABAlAABRAgAQJQAAUQIAECUAAFECABAlAABRAgAQJQAAUQIAECUAAFECABD1afR184Pvvv5m05/EV3/64y9//avr/Of//vs//OvPf73O/wdeww0AIEoAAKIEACBKAACiBAAgSgAAogQAIEoAAKIEACBKAACiBAAgSgAAogQAIEoAAKIEACBKAACiBAAgSgAAogQAIEoAAKIEACBKAACiBAAgSgAAogQAIEoAAKIEACBKAACiBAAgSgAAogQAIEoAAKIEACBKAACiBAAgSgAAogQAIEoAAKIEACBKAACiBAAgSgAAogQAIEoAAKIEACBKAACiBAAgSgAAogQAIEoAAKIEACBKAACiBAAgSgAAogQAIEoAAKIEACBKAACiBAAgSgAAogQAIEoAAKIEACBKAACiBAAgSgAAogQAIEoAAKIEACBKAACiBAAgSgAAogQAIEoAAKIEACBKAACiBAAgSgAAogQAIEoAAKIEACBKAACiBAAgSgAAogQAIEoAAKIEACBKAACiBAAgSgAAogQAIEoAAKIEACBKAACiBAAgSgAAogQAIEoAAKIEACBKAACiBAAgSgAAogQAIEoAAKIEACBKAACiBAAgSgAAogQAIEoAAKIEACBKAACiBAAgSgAAogQAIEoAAKIEACBKAACiBAAgSgAAogQAIEoAAKIEACBKAACiBAAgSgAAogQAIEoAAKIEACBKAACiBAAgSgAAogQAIEoAAKIEACBKAACiBAAgSgAAogQAIEoAAKIEACBKAACiBAAgSgAAogQAIEoAAKIEACBKAACiBAAgSgAAoj6Nvm42993X32z+CuD53AAAogQAIEoAAKIEACBKAACiBAAgSgAAogQAIEoAAKIEACBKAACiBAAgSgAAogQAIEoAAKIEACBKAACiBAAgKhSA3/7z2+ibDNyisyt2DcBfvvzNLW8owB1tupF2DQAAkwQAIEoAAKIEACBKAACiWgHo/HYXMCa1JTYOwKa/dwUcZt9dtHEAAJghAABRuQCkPuADblLbD7kAAPDG3gHY97sX4Axbb6G9AzCmdssDXiO4GYoBAGD7j4AAGLb9DWDsA7jgXQ/4gLGdMLZ/rmP7AAAwRgAAok4IwNgtbOzGB5xnbBuMbZ5LOSEAAAxIB2As+8BJynvgkAAccBcDNnLGzjkkAMPK8QfiG+CcAJwRZOD6jtk25wRgWPwRALLMvgAARB0VgOF7mQcBqBme+uE9c0FHBQCA1zstAMNxHn4cALYzPO/DG+aaTgsAAK90YACGEz38UABsZHjSh3fLZR0YgBnDJwPYghl/25kBOC/UwHMduVXODMAMDwhwKtP9jmMDMJNrpwTOMzPXM/vkyo4NwKSZswJcjYl+r5MDcGq0gUc6eJOcHICXl6l3ziMDnGFmlg/e/i8vpwdg0sy5Aa7AFH/A4TeAyUvAy4vTAxub3P5nP/67AbzK5BkCnsLkftT5N4D5S4B7AGxnfvsf//gfugHMv5fz5wl4jPlpnd8YW0jcAN6Yf0fnTxVwb/NzOr8rdhEKwBLzZwu4HxN6k1YAloTdCYNrWjKbS7bELloBWPJBkO+E4YJs/wG5AGgAnMf2H1MMwCpLzhwwySQO++Szz78Y/sdbW3hoUh8awnWY4kndG8DCrb3wFAKvtHDuFm6DvXQDsOrLgDcWnkXgoxZOXHb7v7yEPwL60cKTtDYqwP8zsAulbwBvrO3/2tMJvG3tfK2d/R11vwR+x9qDtbwrEGdC70EAfrL8hMkAzDOY9yMAd7xg/shNEwbcY/V7LHubALzrTmfOsYPXM4aPIQDvcb/DJwPwYabvkQTg/e56CmUA/p+hezwB+Fn3Po5v+HqAOIP2RALwzAvp25SAlMfsfc9YHyYAH/ewk+pOwPFM06UIwKs8+NT+yLWAAxifyxKAGzzrHL9DFbgsM7IXAbjNRc438HM8Ib2ePwZ3G2cLrsyE3sQNYJCrAFyK1T9AAKbIADyd1T/MR0BTnDx4LjM4ww1gDVcBeDCrf54ArCQD8ABW/yoCsJ4MwJ1Y/WsJwL3IACxk9d+DANyXDMAkq/9+BOBBlABuYu8/gAA8lAzAR1n9DyMAz6EE8A57//EE4MmUgDh7/4kE4ELEgAhL/yIE4Lr0gGPY+NckAJtRBS7Ort+IAABE+WugAFECABAlAABRAgAQJQAAUQIAECUAAFECABAlAABRAgAQJQAAUQIAECUAAFECABAlAABRAgAQJQAAUQIAECUAAFECABAlAABRAgAQJQAAUQIAECUAAFECABAlAABRAgAQJQAAUQIAECUAAFECABAlAABRAgAQJQAAUQIAECUAAFECABAlAABRAgAQJQAAUQIAECUAAFECABAlAABRAgAQJQAAUQIAECUAAFECABAlAABRAgAQJQAAUQIAECUAAFECABAlAABRAgAQJQAAUf8BYChxE1PVZZwAAAAASUVORK5CYII=" | base64 -d > "$WEBROOT/icon-512.png"

chmod -R 755 "$WEBROOT"
chmod 644 "$WEBROOT"/*.html "$WEBROOT"/*.json "$WEBROOT"/*.js "$WEBROOT"/*.png

echo "2) nginx location /telco/..."
if grep -q "location /telco/ {" "$NGINX_CONF"; then
  echo "   location dah ada, skip."
else
  sed -i '$ i\
    location /telco/ {\
        alias '"$WEBROOT"'/;\
        index index.html;\
        try_files $uri $uri/ /telco/index.html;\
    }' "$NGINX_CONF"
  echo "   location ditambah."
fi

echo "3) Cek & reload nginx..."
nginx -t
systemctl reload nginx

DOMAIN=$(cat /etc/xray/domain 2>/dev/null || echo "DOMAIN-KAU")

echo
echo "=== SIAP ==="
echo "Buka app kat: https://$DOMAIN/telco/"
echo "(Guna link ni - bukan link claude.ai - supaya Test Sambungan & Buat Akaun Sebenar boleh jalan)"

