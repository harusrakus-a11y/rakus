#!/bin/bash
# lagu-panel.sh : panel web untuk tukar lagu intro app Kancil
# Guna: bash lagu-panel.sh [port]     (default 8088)
set -e
[ "$(id -u)" = 0 ] || { echo "Jalankan sebagai root"; exit 1; }
PORT="${1:-8088}"
D=/opt/kancil-lagu
mkdir -p "$D/files"
if ! command -v python3 >/dev/null 2>&1; then
  apt-get update -y >/dev/null 2>&1 || true
  apt-get install -y python3 >/dev/null 2>&1 || true
fi
command -v python3 >/dev/null 2>&1 || { echo "python3 tak ada"; exit 1; }
cat > "$D/server.py" <<'PYEOF'
#!/usr/bin/env python3
# Panel lagu Kancil v2: /lagu.json (awam, dibaca app), /nota (awam, nota ikut cap jari UUID, boleh ada gambar/video), /dev (app lapor peranti, jawab sekat atau tidak) dan /admin (log masuk, urus lagu, nota dan peranti).
import os, re, json, time, datetime, secrets, hmac, hashlib, ssl, html, mimetypes, threading, subprocess, shutil, glob, urllib.request, urllib.parse
from concurrent.futures import ThreadPoolExecutor
from http.cookies import SimpleCookie
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from email.parser import BytesParser
from email.policy import HTTP

VER = 18
BASE = os.environ.get("KL_DIR", "/opt/kancil-lagu")
PORT_FILE = BASE + "/port"
PORT = int(os.environ.get("KL_PORT") or (open(PORT_FILE).read().strip() if os.path.exists(PORT_FILE) else "8088"))
PASS_FILE = BASE + "/pass"
SONG_FILE = BASE + "/lagu.json"
GEO_FILE = BASE + "/geocache.json"
NOTE_FILE = BASE + "/nota.json"
DEV_FILE = BASE + "/dev.json"
DEVCFG_FILE = BASE + "/devcfg.json"
XRAY_CFG = os.environ.get("KL_XRAY", "/etc/xray/config.json")
FILES = BASE + "/files"
MAX_UPLOAD = 30 * 1024 * 1024
MAX_FORM = 200 * 1024
MAX_SONGS = 40
MAX_NOTES = 500
MAX_DEV = 3000
MAX_NOTE_LEN = 300
MAX_SCAN = 200 * 1024
AUDIO = (".mp3", ".m4a", ".aac", ".ogg", ".opus", ".wav", ".flac")
IMAGE = (".jpg", ".jpeg", ".png", ".webp", ".gif")
VIDEO = (".mp4", ".webm", ".3gp", ".mov")
MEDIA = IMAGE + VIDEO
UA = "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0 Safari/537.36"
os.makedirs(FILES, exist_ok=True)
lock = threading.Lock()
fails = {}
sessions = {}
nonces = {}
USE_TLS = False

# ---------------------------------------------------------------- bahasa
T = {
    "ms": {
        "title": "Lagu Kancil",
        "sub": "Lagu ini keluar bila sesiapa buka app, tak kira config VLESS mana. Tukar di sini, app tukar sendiri.",
        "pass": "Kata laluan", "login": "Masuk", "logout": "Keluar",
        "now": "Sekarang", "on": "AKTIF", "off": "MATI", "n_songs": "lagu", "ver": "Versi",
        "playlist": "Senarai lagu", "empty": "Belum ada lagu. Tambah di bawah.",
        "up": "Naik", "down": "Turun", "del": "Buang", "clear": "Buang semua", "sure": "Buang semua lagu?",
        "opts": "Tetapan", "active": "Lagu aktif", "loop": "Ulang senarai", "shuffle": "Rawak", "dl": "Muat turun dulu (tak patah, tapi lambat mula)", "save": "Simpan tetapan",
        "search": "Cari di YouTube", "search_ph": "Nama lagu atau artis", "search_btn": "Cari",
        "results": "Hasil carian", "pick_add": "Tambah yang dipilih",
        "no_results": "Tiada hasil, atau carian YouTube gagal. Cuba lagi atau tampal pautan.",
        "links": "Tampal pautan", "links_ph": "Satu baris satu: pautan YouTube, pautan playlist YouTube, pautan mp3 atau nama lagu",
        "add": "Tambah", "upload": "Upload fail lagu", "upload_btn": "Upload",
        "yt": "YouTube", "url": "Pautan mp3", "search_t": "Carian",
        "m_saved": "Siap disimpan. App tukar lagu sendiri dalam beberapa saat.",
        "m_added": "lagu ditambah.", "m_none": "Tiada lagu ditambah.", "m_removed": "Lagu dibuang.",
        "m_cleared": "Semua lagu dibuang.", "m_badfile": "Fail mesti lagu (mp3, m4a, aac, ogg, wav, flac).",
        "m_toobig": "Fail terlalu besar (maksimum 30MB).", "m_full": "Senarai penuh (maksimum 40 lagu).",
        "m_wrong": "Password salah.", "m_many": "Terlalu banyak cubaan salah. Tunggu 10 minit.",
        "nav_notes": "Nota pelanggan", "nav_songs": "Lagu", "ntitle": "Nota Kancil",
        "nsub": "Hantar nota atau tarikh tamat ke skrin utama app pelanggan: untuk semua orang, atau untuk UUID tertentu sahaja. App ambil bila dibuka.",
        "n_all": "Nota untuk semua pelanggan", "n_all_ph": "Tulis nota. Kosongkan dan simpan untuk buang.", "n_save": "Simpan",
        "n_one": "Nota untuk pelanggan tertentu", "n_uuid": "UUID, satu baris satu pelanggan (boleh letak nama selepas UUID)",
        "n_uuid_ph": "aaaa-bbbb-cccc-dddd Ali", "n_text": "Nota", "n_text_ph": "Contoh: Akaun tamat 30 Dis, sila hubungi admin.",
        "n_send": "Hantar nota", "n_list": "Nota pelanggan", "n_empty": "Belum ada nota untuk pelanggan tertentu.",
        "n_clear": "Buang semua nota pelanggan", "n_sure": "Buang semua nota pelanggan?", "n_rm": "Buang",
        "m_nsaved": "Nota untuk semua disimpan.", "m_nremoved": "Nota dibuang.", "m_ncleared": "Semua nota pelanggan dibuang.",
        "m_nadded": "pelanggan dapat nota. App tunjuk bila dibuka.", "m_nbad": "Letak sekurang-kurangnya satu UUID, dan tulis nota atau pilih tarikh tamat.",
        "m_nfull": "Terlalu banyak nota (maksimum 500).",
        "n_scan": "Cari UUID dari VPS lain", "n_scan_ph": "Tampal baris akaun dari mana-mana VPS (baris #vl/#vm/#tr + baris id/password selepasnya)",
        "n_scan_btn": "Jana", "n_scan_res": "Dijumpai, tekan untuk guna", "n_scan_none": "Tiada akaun dijumpai dalam teks itu.",
        "n_media": "Gambar / video (pilihan, 30MB)", "n_rmimg": "Buang gambar/video sedia ada", "n_rmimg_btn": "Buang gambar", "n_watch": "Tonton video",
        "m_nbadfile": "Fail mesti gambar atau video (jpg, png, webp, gif, mp4, webm, 3gp, mov).",
        "n_sound": "Bunyi (pilihan, 30MB)", "n_rmsnd": "Buang bunyi sedia ada", "n_rmsnd_btn": "Buang bunyi", "n_listen": "Dengar bunyi",
        "m_nbadsnd": "Fail mesti bunyi (mp3, m4a, aac, ogg, wav, flac).",
        "n_exp": "Tarikh tamat akaun (pilihan, app tunjuk baki hari)", "n_exp_is": "Tamat",
        "n_auto": "Akaun dikesan automatik dari VPS ni (tarikh tamat terus dibaca dari xray):",
        "nav_dev": "Peranti", "dtitle": "Peranti Kancil",
        "dsub": "Peranti yang pakai app. Block = app peranti itu crash sendiri. Peranti root: pemilik pilih polisinya sendiri di bawah, atau Block dan Benarkan satu-satu.",
        "d_total": "Jumlah", "d_root": "Root", "d_blk": "Disekat", "d_f_all": "Semua", "d_f_root": "Root sahaja", "d_f_blk": "Disekat sahaja",
        "d_empty": "Tiada peranti. Ia muncul bila pelanggan buka app versi baru.", "d_root_yes": "ROOT", "d_root_maybe": "MUNGKIN ROOT",
        "d_root_no": "tak root", "d_blocked": "DISEKAT", "d_new": "BARU", "d_block": "Block", "d_unblock": "Unblock", "d_del": "Buang",
        "d_acc": "Akaun", "d_first": "Mula", "d_last": "Terakhir", "d_app": "App", "d_sure_block": "Block peranti ini? App dia akan crash.",
        "d_sure_del": "Buang peranti ini dari senarai?", "d_never": "tadi", "d_min": "min lalu", "d_hour": "jam lalu", "d_day": "hari lalu",
        "m_dblocked": "Peranti disekat. App dia crash dalam beberapa saat (atau bila dibuka).", "m_dunblocked": "Peranti dibuka semula.",
        "m_ddeleted": "Peranti dibuang dari senarai.",
        "d_cfg": "Tetapan root", "d_rd": "Kesan root dalam app (kalau dimatikan, app tak periksa dan senarai tunjuk tak diperiksa)",
        "d_pol": "Polisi peranti root", "d_pol_allow": "Benarkan semua (root cuma ditunjuk di senarai)",
        "d_pol_root": "Block peranti ROOT", "d_pol_maybe": "Block peranti ROOT dan MUNGKIN ROOT",
        "d_pol_note": "Peranti yang dibenarkan atau di-Block satu-satu tak kena polisi ini. Kesan root tak sempurna (Magisk yang disorok boleh lepas).",
        "d_save": "Simpan", "d_allow": "Benarkan", "d_reset": "Ikut polisi", "d_allowed": "DIBENARKAN", "d_by_pol": "polisi root",
        "d_root_off": "root tak diperiksa", "m_dcfg": "Tetapan root disimpan.", "m_dreset": "Peranti ikut polisi semula.",
        "m_dallowed": "Peranti dibenarkan.",
        "d_f_tool": "Magisk/KernelSU/USB debug", "d_k_mg": "MAGISK", "d_k_ks": "KERNELSU", "d_k_ap": "APATCH", "d_k_su": "SU",
        "d_k_usb": "USB DEBUG ON", "d_k_dev": "MOD PEMBANGUN ON", "d_k_wd": "DEBUG WAYARLES ON",
        "d_telco": "Telco", "d_ip": "IP", "d_bat": "Bateri", "d_loc": "Lokasi", "d_loc_on": "ON", "d_loc_off": "OFF",
        "d_using": "Guna server", "d_map": "Peta peranti (anggaran drpd IP)",
    },
    "en": {
        "title": "Kancil Song",
        "sub": "This song plays when anyone opens the app, whichever VLESS config they use. Change it here and the app switches by itself.",
        "pass": "Password", "login": "Log in", "logout": "Log out",
        "now": "Now", "on": "ON", "off": "OFF", "n_songs": "songs", "ver": "Version",
        "playlist": "Playlist", "empty": "No songs yet. Add some below.",
        "up": "Up", "down": "Down", "del": "Remove", "clear": "Remove all", "sure": "Remove all songs?",
        "opts": "Settings", "active": "Song active", "loop": "Repeat playlist", "shuffle": "Shuffle", "dl": "Download first (no stutter, slower start)", "save": "Save settings",
        "search": "Search YouTube", "search_ph": "Song or artist name", "search_btn": "Search",
        "results": "Search results", "pick_add": "Add selected",
        "no_results": "No results, or the YouTube search failed. Try again or paste a link.",
        "links": "Paste links", "links_ph": "One per line: YouTube link, YouTube playlist link, mp3 link or a song name",
        "add": "Add", "upload": "Upload a song file", "upload_btn": "Upload",
        "yt": "YouTube", "url": "mp3 link", "search_t": "Search",
        "m_saved": "Saved. The app switches song by itself in a few seconds.",
        "m_added": "songs added.", "m_none": "No songs added.", "m_removed": "Song removed.",
        "m_cleared": "All songs removed.", "m_badfile": "File must be a song (mp3, m4a, aac, ogg, wav, flac).",
        "m_toobig": "File too large (30MB maximum).", "m_full": "Playlist is full (40 songs maximum).",
        "m_wrong": "Wrong password.", "m_many": "Too many wrong attempts. Wait 10 minutes.",
        "nav_notes": "Customer notes", "nav_songs": "Songs", "ntitle": "Kancil Notes",
        "nsub": "Send a note or an expiry date to the app home screen: to everyone, or only to a specific UUID. The app fetches it when opened.",
        "n_all": "Note for all customers", "n_all_ph": "Write a note. Leave empty and save to remove it.", "n_save": "Save",
        "n_one": "Note for specific customers", "n_uuid": "UUIDs, one per line (a name may follow the UUID)",
        "n_uuid_ph": "aaaa-bbbb-cccc-dddd Ali", "n_text": "Note", "n_text_ph": "Example: Account expires 30 Dec, please contact admin.",
        "n_send": "Send note", "n_list": "Customer notes", "n_empty": "No notes for specific customers yet.",
        "n_clear": "Remove all customer notes", "n_sure": "Remove all customer notes?", "n_rm": "Remove",
        "m_nsaved": "Note for everyone saved.", "m_nremoved": "Note removed.", "m_ncleared": "All customer notes removed.",
        "m_nadded": "customers got the note. The app shows it when opened.", "m_nbad": "Enter at least one UUID, and write a note or pick an expiry date.",
        "m_nfull": "Too many notes (500 maximum).",
        "n_scan": "Find UUID from another VPS", "n_scan_ph": "Paste account lines from any VPS (#vl/#vm/#tr line + the id/password line after it)",
        "n_scan_btn": "Generate", "n_scan_res": "Found, tap to use", "n_scan_none": "No accounts found in that text.",
        "n_media": "Image / video (optional, 30MB)", "n_rmimg": "Remove existing image/video", "n_rmimg_btn": "Remove image", "n_watch": "Watch video",
        "m_nbadfile": "File must be an image or video (jpg, png, webp, gif, mp4, webm, 3gp, mov).",
        "n_sound": "Sound (optional, 30MB)", "n_rmsnd": "Remove existing sound", "n_rmsnd_btn": "Remove sound", "n_listen": "Listen to sound",
        "m_nbadsnd": "File must be a sound (mp3, m4a, aac, ogg, wav, flac).",
        "n_exp": "Account expiry date (optional, the app shows days left)", "n_exp_is": "Expires",
        "n_auto": "Accounts detected automatically on this VPS (expiry read straight from xray):",
        "nav_dev": "Devices", "dtitle": "Kancil Devices",
        "dsub": "Devices using the app. Block = the app on that device crashes by itself. Rooted devices: the owner picks the policy below, or blocks and allows one by one.",
        "d_total": "Total", "d_root": "Rooted", "d_blk": "Blocked", "d_f_all": "All", "d_f_root": "Rooted only", "d_f_blk": "Blocked only",
        "d_empty": "No devices. They appear when customers open the new app version.", "d_root_yes": "ROOTED", "d_root_maybe": "MAYBE ROOTED",
        "d_root_no": "not rooted", "d_blocked": "BLOCKED", "d_new": "NEW", "d_block": "Block", "d_unblock": "Unblock", "d_del": "Remove",
        "d_acc": "Accounts", "d_first": "First seen", "d_last": "Last seen", "d_app": "App", "d_sure_block": "Block this device? Its app will crash.",
        "d_sure_del": "Remove this device from the list?", "d_never": "just now", "d_min": "min ago", "d_hour": "h ago", "d_day": "d ago",
        "m_dblocked": "Device blocked. Its app crashes within seconds (or when opened).", "m_dunblocked": "Device unblocked.",
        "m_ddeleted": "Device removed from the list.",
        "d_cfg": "Root settings", "d_rd": "Detect root in the app (if off, the app does not check and the list shows not checked)",
        "d_pol": "Policy for rooted devices", "d_pol_allow": "Allow all (rooted devices are only shown in the list)",
        "d_pol_root": "Block ROOTED devices", "d_pol_maybe": "Block ROOTED and MAYBE ROOTED devices",
        "d_pol_note": "Devices you allowed or blocked one by one are not affected by this policy. Root detection is not perfect (hidden Magisk can slip through).",
        "d_save": "Save", "d_allow": "Allow", "d_reset": "Follow policy", "d_allowed": "ALLOWED", "d_by_pol": "root policy",
        "d_root_off": "root not checked", "m_dcfg": "Root settings saved.", "m_dreset": "Device follows the policy again.",
        "m_dallowed": "Device allowed.",
        "d_f_tool": "Magisk/KernelSU/USB debug", "d_k_mg": "MAGISK", "d_k_ks": "KERNELSU", "d_k_ap": "APATCH", "d_k_su": "SU",
        "d_k_usb": "USB DEBUG ON", "d_k_dev": "DEV OPTIONS ON", "d_k_wd": "WIRELESS DEBUG ON",
        "d_telco": "Carrier", "d_ip": "IP", "d_bat": "Battery", "d_loc": "Location", "d_loc_on": "ON", "d_loc_off": "OFF",
        "d_using": "Using server", "d_map": "Device map (approx. from IP)",
    },
}


def esc(x):
    return html.escape(str(x), quote=True)


# ---------------------------------------------------------------- keadaan
def blank():
    return {"on": False, "v": 0, "loop": True, "shuffle": False, "dl": False, "songs": []}


def load():
    try:
        d = json.load(open(SONG_FILE))
    except Exception:
        return blank()
    if not isinstance(d, dict):
        return blank()
    songs = d.get("songs")
    if not isinstance(songs, list):
        songs = []
        if d.get("src"):
            songs = [{"type": d.get("type", "yt"), "src": d["src"], "title": d.get("title", "")}]
    clean = []
    for s in songs:
        if isinstance(s, dict) and s.get("src") and s.get("type") in ("yt", "url", "search"):
            clean.append({"type": s["type"], "src": str(s["src"])[:500], "title": str(s.get("title", ""))[:150]})
    try:
        v = int(d.get("v", 0))
    except (TypeError, ValueError):
        v = 0
    return {"on": bool(d.get("on")), "v": v, "loop": bool(d.get("loop", True)), "shuffle": bool(d.get("shuffle", False)),
            "dl": bool(d.get("dl", False)), "songs": clean[:MAX_SONGS]}


def save(d):
    d["v"] = int(d.get("v", 0)) + 1
    out = dict(d)
    out["ts"] = int(time.time())
    first = d["songs"][0] if d["songs"] else {}
    # salinan lagu pertama untuk app lama
    out["type"] = first.get("type", "yt")
    out["src"] = first.get("src", "")
    out["title"] = first.get("title", "")
    if not d["songs"]:
        out["on"] = False
        d["on"] = False
    tmp = SONG_FILE + ".tmp"
    with open(tmp, "w") as f:
        json.dump(out, f, ensure_ascii=False)
    os.replace(tmp, SONG_FILE)
    used = set()
    for s in d["songs"]:
        m = re.search(r"/f/([A-Za-z0-9._-]+)$", s["src"])
        if m:
            used.add(m.group(1))
    for old in os.listdir(FILES):
        if old not in used:
            try:
                os.remove(os.path.join(FILES, old))
            except OSError:
                pass


# ---------------------------------------------------------------- nota
UU_RX = re.compile(r"^[A-Za-z0-9._:@-]{4,80}$")


def uhash(u):
    """Cap jari UUID (32 hex). App hantar cap jari, bukan UUID, supaya UUID tak terdedah."""
    return hashlib.sha256(u.strip().lower().encode("utf-8")).hexdigest()[:32]


_xc = {"m": None, "d": {}}
XR_MARK = re.compile(r"^#(?:vl|vlg|vm|vmg|tr|trg) (\S+) (\d{4}-\d{2}-\d{2})\s*$")
XR_ID = re.compile(r'"(?:id|password)"\s*:\s*"([^"]{4,80})"')
DATE_RX = re.compile(r"^\d{4}-\d{2}-\d{2}$")


def okdate(x):
    if not DATE_RX.match(x or ""):
        return False
    try:
        datetime.date.fromisoformat(x)
        return True
    except ValueError:
        return False


def xray_exp():
    """cap jari UUID -> tarikh tamat, dibaca terus dari config xray VPS ni (baris '#vl user 2026-12-31' dan baris klien selepasnya)."""
    return {h: v[0] for h, v in xray_info().items()}


def parse_account_lines(text):
    """Baca baris '#vl nama 2026-12-31' + baris id/password selepasnya, dari mana-mana teks (fail xray
    atau tampalan pemilik dari VPS lain). Pulangkan senarai (nama, tarikh_atau_kosong, uuid)."""
    out = []
    pend = None
    for line in (text or "").splitlines():
        if pend:
            mm = XR_ID.search(line)
            if mm:
                out.append((pend[0][:40], pend[1] if okdate(pend[1]) else "", mm.group(1)))
            pend = None
            continue
        mk = XR_MARK.match(line.strip())
        if mk:
            pend = (mk.group(1), mk.group(2))
    return out[:200]


def xray_info():
    """cap jari UUID -> (tarikh tamat, nama akaun), dibaca terus dari config xray VPS ni."""
    try:
        m = os.stat(XRAY_CFG).st_mtime
    except OSError:
        return {}
    if _xc["m"] == m:
        return _xc["d"]
    d = {}
    try:
        text = open(XRAY_CFG, errors="replace").read()
    except OSError:
        return {}
    for name, date, uuid in parse_account_lines(text):
        if date:
            d[uhash(uuid)] = (date, name)
    _xc["m"], _xc["d"] = m, d
    return d


# ---------------------------------------------------------------- peranti
devs = {}
dev_dirty = [False]
cfg = {"rd": 1, "pol": "allow"}
FIELD_RX = re.compile(r"[^\w .+/():-]")
ID32 = re.compile(r"^[0-9a-f]{32}$")


def clean(v, n=40):
    return FIELD_RX.sub("", str(v))[:n].strip()


def cfg_load():
    try:
        c = json.load(open(DEVCFG_FILE))
        cfg["rd"] = 0 if c.get("rd") == 0 else 1
        cfg["pol"] = c.get("pol") if c.get("pol") in ("allow", "root", "maybe") else "allow"
    except Exception:
        pass


def cfg_save():
    tmp = DEVCFG_FILE + ".tmp"
    with open(tmp, "w") as f:
        json.dump(cfg, f)
    os.chmod(tmp, 0o600)
    os.replace(tmp, DEVCFG_FILE)


def blocked(e):
    """Disekat? Pilihan pemilik (ov: 1 block, 2 benar) menang atas polisi root."""
    if e["ov"] == 1:
        return True
    if e["ov"] == 2:
        return False
    return (cfg["pol"] == "root" and e["x"] == 2) or (cfg["pol"] == "maybe" and e["x"] in (1, 2))


def dload():
    cfg_load()
    try:
        d = json.load(open(DEV_FILE))
    except Exception:
        d = {}
    out = {}
    if isinstance(d, dict):
        for k, e in d.items():
            if ID32.match(str(k)) and isinstance(e, dict):
                try:
                    out[k] = {"m": clean(e.get("m", "")), "b": clean(e.get("b", "")), "s": int(e.get("s") or 0), "r": clean(e.get("r", ""), 12),
                              "x": min(3, max(0, int(e.get("x") or 0))), "k": int(e.get("k") or 0) & 255, "v": clean(e.get("v", ""), 16),
                              "t": clean(e.get("t", ""), 30), "ip": clean(e.get("ip", ""), 46),
                              "cc": clean(e.get("cc", ""), 4), "bt": min(100, max(-1, int(e.get("bt") if e.get("bt") is not None else -1))),
                              "lo": 1 if e.get("lo") else 0,
                              "f": [h for h in (e.get("f") or []) if ID32.match(str(h))][:40],
                              "ah": clean(e.get("ah", ""), 80),
                              "fs": int(e.get("fs") or 0), "ls": int(e.get("ls") or 0),
                              "ov": int(e["ov"]) if e.get("ov") in (0, 1, 2) else (1 if e.get("blk") else 0)}
                except (TypeError, ValueError):
                    pass
    devs.clear()
    devs.update(out)


def dflush():
    with lock:
        if not dev_dirty[0]:
            return
        dev_dirty[0] = False
        data = json.dumps(devs, ensure_ascii=False)
    tmp = DEV_FILE + ".tmp"
    with open(tmp, "w") as f:
        f.write(data)
    os.chmod(tmp, 0o600)
    os.replace(tmp, DEV_FILE)


def dev_flusher():
    while True:
        time.sleep(20)
        try:
            dflush()
        except Exception:
            pass


def dev_report(f, ip=""):
    """Terima laporan app. Jawapan JSON: b = 1 kalau peranti disekat; rd = 1 kalau app patut kesan root; need = 1 kalau app patut hantar laporan penuh."""
    i = one(f, "i")
    if not ID32.match(i):
        return None
    now = int(time.time())
    full = bool(one(f, "m") or one(f, "x"))
    with lock:
        e = devs.get(i)
        if e is None:
            if not full:
                return {"b": 0, "rd": cfg["rd"], "need": 1}
            if len(devs) >= MAX_DEV:
                old = [k for k, v in devs.items() if v["ov"] != 1]
                if not old:
                    return {"b": 0, "rd": cfg["rd"]}
                devs.pop(min(old, key=lambda k: devs[k]["ls"]), None)
            e = devs[i] = {"m": "", "b": "", "s": 0, "r": "", "x": 0, "k": 0, "v": "", "t": "", "ip": "", "cc": "", "bt": -1, "lo": 0, "f": [], "ah": "", "fs": now, "ls": now, "ov": 0}
        if full:
            e["m"], e["b"], e["r"], e["v"] = clean(one(f, "m")), clean(one(f, "b")), clean(one(f, "r"), 12), clean(one(f, "v"), 16)
            try:
                e["s"] = int(one(f, "s") or 0)
            except ValueError:
                e["s"] = 0
            xv = one(f, "x")
            e["x"] = 3 if xv == "3" else (2 if xv == "2" else (1 if xv == "1" else 0))
            try:
                e["k"] = int(one(f, "k") or 0) & 255
            except ValueError:
                e["k"] = 0
            e["t"] = clean(one(f, "t"), 30)
            e["cc"] = clean(one(f, "cc"), 4)
            try:
                e["bt"] = min(100, max(-1, int(one(f, "bt") or -1)))
            except ValueError:
                e["bt"] = -1
            e["lo"] = 1 if one(f, "lo") == "1" else 0
            e["f"] = [h for h in one(f, "f").lower().split(",") if ID32.match(h)][:40]
            # "ah" = host:port server yg AKTIF dalam app sekarang (bukan uuid/password, bukan rahsia) —
            # supaya owner nampak device ni betul2 sambung ke VPS/server mana, walaupun config tu bukan
            # account yg owner kenal (selesaikan kekeliruan "ikut VPS lain").
            e["ah"] = clean(one(f, "ah"), 80)
        if ip:
            e["ip"] = clean(ip, 46)
        e["ls"] = now
        dev_dirty[0] = True
        return {"b": 1 if blocked(e) else 0, "rd": cfg["rd"]}


def dev_names(e):
    info = xray_info()
    names = []
    for h in e["f"]:
        n = info.get(h, ("", ""))[1]
        if n and n not in names:
            names.append(n)
    return names[:4]


MEDIA_URL_RX = re.compile(r"^https?://[^\s\"'<>]{1,300}$")


def media_of(e):
    """(url, jenis) yang sah daripada entri nota, atau ("", "") kalau tiada/tak sah."""
    img = str(e.get("img", ""))
    ik = str(e.get("ik", ""))
    if ik in ("i", "v") and MEDIA_URL_RX.match(img):
        return img, ik
    return "", ""


def sound_of(e):
    """URL bunyi nota (berasingan drpd gambar/video) yg sah, atau "" kalau tiada/tak sah."""
    snd = str(e.get("snd", ""))
    return snd if MEDIA_URL_RX.match(snd) else ""


def nblank():
    return {"all": None, "list": []}


def nload():
    try:
        d = json.load(open(NOTE_FILE))
    except Exception:
        return nblank()
    if not isinstance(d, dict):
        return nblank()
    a = d.get("all")
    alln = None
    if isinstance(a, dict):
        img, ik = media_of(a)
        snd = sound_of(a)
        if str(a.get("t", "")).strip() or img or snd:
            alln = {"t": str(a.get("t", ""))[:MAX_NOTE_LEN], "ts": int(a.get("ts") or 0), "img": img, "ik": ik, "snd": snd}
    out = []
    for e in d.get("list") or []:
        if not isinstance(e, dict) or not UU_RX.match(str(e.get("u", ""))):
            continue
        x = str(e.get("x", "")) if okdate(str(e.get("x", ""))) else ""
        t = str(e.get("t", "")).strip()[:MAX_NOTE_LEN]
        img, ik = media_of(e)
        snd = sound_of(e)
        if t or x or img or snd:
            u = str(e["u"]).strip().lower()
            out.append({"u": u, "h": uhash(u), "n": str(e.get("n", ""))[:40], "t": t, "x": x, "img": img, "ik": ik, "snd": snd, "ts": int(e.get("ts") or 0)})
    return {"all": alln, "list": out[:MAX_NOTES]}


def nsave(d):
    tmp = NOTE_FILE + ".tmp"
    with open(tmp, "w") as f:
        json.dump({"all": d["all"], "list": [{k: e[k] for k in ("u", "n", "t", "x", "img", "ik", "snd", "ts")} for e in d["list"]]}, f, ensure_ascii=False)
    os.chmod(tmp, 0o600)
    os.replace(tmp, NOTE_FILE)


def nota_for(hs):
    """Nota untuk semua + nota yang padan dengan cap jari [hs]. Tak pernah pulangkan UUID."""
    d = nload()
    want = {h for h in hs if re.fullmatch(r"[0-9a-f]{32}", h)}
    mine = sorted(({"t": e["t"], "img": e["img"], "ik": e["ik"], "snd": e["snd"], "ts": e["ts"]} for e in d["list"] if e["h"] in want and (e["t"] or e["img"] or e["snd"])), key=lambda x: -x["ts"])
    auto = xray_exp()
    ex = {h: auto[h] for h in want if h in auto}
    for e in d["list"]:  # tarikh yang pemilik taip menggantikan yang dibaca automatik
        if e["h"] in want and e["x"]:
            ex[e["h"]] = e["x"]
    a = d["all"]
    return {"all": a["t"] if a else "", "aimg": a["img"] if a else "", "aik": a["ik"] if a else "",
            "asnd": a["snd"] if a else "", "ats": a["ts"] if a else 0, "mine": mine[:5], "exp": sorted(set(ex.values()))[:10]}


def save_media(f, mkurl):
    """Upload (borang [f], medan "f"). Pulangkan (url, jenis) atau ("", "") kalau tiada/tak sah fail."""
    up = f.get("f", [None])[0]
    if not isinstance(up, tuple) or not up[1]:
        return "", "", None
    fn, data = up
    ext = os.path.splitext(fn or "")[1].lower()
    if ext not in MEDIA:
        return "", "", "nbadfile"
    name = secrets.token_hex(6) + ext
    with open(os.path.join(FILES, name), "wb") as w:
        w.write(data)
    return mkurl(name), ("v" if ext in VIDEO else "i"), None


def save_sound(f, mkurl):
    """Upload bunyi nota (borang [f], medan "sf") - berasingan drpd gambar/video sendiri, supaya boleh
    tukar bunyi notis bila2 masa tanpa upload gambar/video baru. Pulangkan (url, ralat)."""
    up = f.get("sf", [None])[0]
    if not isinstance(up, tuple) or not up[1]:
        return "", None
    fn, data = up
    ext = os.path.splitext(fn or "")[1].lower()
    if ext not in AUDIO:
        return "", "nbadsnd"
    name = secrets.token_hex(6) + ext
    with open(os.path.join(FILES, name), "wb") as w:
        w.write(data)
    return mkurl(name), None


def nact(d, f, a, mkurl):
    """Ubah nota [d] ikut tindakan [a]. Pulangkan (kod mesej, bilangan)."""
    now = int(time.time())
    img, ik, err = save_media(f, mkurl)
    if err:
        return err, 0
    snd, serr = save_sound(f, mkurl)
    if serr:
        return serr, 0
    rmimg = one(f, "rmimg") == "1"
    rmsnd = one(f, "rmsnd") == "1"
    if a == "all":
        txt = one(f, "t").strip()[:MAX_NOTE_LEN]
        cur = d["all"] or {}
        if not img and not rmimg:
            img, ik = cur.get("img", ""), cur.get("ik", "")
        if not snd and not rmsnd:
            snd = cur.get("snd", "")
        d["all"] = {"t": txt, "ts": now, "img": img, "ik": ik, "snd": snd} if (txt or img or snd) else None
        return ("nsaved" if (txt or img or snd) else "nremoved"), 0
    if a == "add":
        txt = one(f, "t").strip()[:MAX_NOTE_LEN]
        xd = one(f, "x").strip()
        if xd and not okdate(xd):
            return "nbad", 0
        idx = {e["h"]: e for e in d["list"]}
        n = 0
        for line in one(f, "u").splitlines():
            parts = line.strip().split(None, 1)
            if not parts or not UU_RX.match(parts[0]):
                continue
            u = parts[0].lower()
            name = parts[1].strip()[:40] if len(parts) > 1 else ""
            h = uhash(u)
            if h in idx:
                e = idx[h]
                if txt:
                    e["t"], e["ts"] = txt, now
                if xd:
                    e["x"] = xd
                if name:
                    e["n"] = name
                if img:
                    e["img"], e["ik"] = img, ik
                elif rmimg:
                    e["img"], e["ik"] = "", ""
                if snd:
                    e["snd"] = snd
                elif rmsnd:
                    e["snd"] = ""
            else:
                if len(d["list"]) >= MAX_NOTES:
                    return ("nfull", n) if n == 0 else ("nadded", n)
                e = {"u": u, "h": h, "n": name, "t": txt, "x": xd, "img": img, "ik": ik, "snd": snd, "ts": now}
                d["list"].append(e)
                idx[h] = e
            n += 1
        if (not txt and not xd and not img and not snd) or n == 0:
            return "nbad", 0
        return "nadded", n
    if a.startswith("delimg:"):
        h = a[7:]
        for e in d["list"]:
            if e["h"] == h:
                e["img"], e["ik"] = "", ""
        return "nremoved", 0
    if a.startswith("delsnd:"):
        h = a[7:]
        for e in d["list"]:
            if e["h"] == h:
                e["snd"] = ""
        return "nremoved", 0
    if a.startswith("del:"):
        h = a[4:]
        d["list"] = [e for e in d["list"] if e["h"] != h]
        return "nremoved", 0
    if a == "clear":
        d["list"] = []
        return "ncleared", 0
    return "nsaved", 0


# ---------------------------------------------------------------- YouTube
YT_KEY = "AIzaSyAO_FJ2SlqU8Q4STEHLGCilw_Y9_11qcW8"  # kunci awam klien web YouTube
ID_RX = re.compile(r"^[A-Za-z0-9_-]{11}$")


def http_get(url, timeout=8, limit=3_000_000, data=None, headers=None):
    h = {"User-Agent": UA, "Accept-Language": "en-US,en;q=0.9", "Cookie": "CONSENT=YES+cb; SOCS=CAI"}
    h.update(headers or {})
    req = urllib.request.Request(url, data=data, headers=h)
    with urllib.request.urlopen(req, timeout=timeout) as r:
        return r.read(limit).decode("utf-8", "replace")


_geo_cache = None
_geo_lock = threading.Lock()
PRIV_IP_RX = re.compile(r"^(127\.|10\.|192\.168\.|172\.(1[6-9]|2\d|3[01])\.|::1$|f[cd])")


def _geo_load():
    global _geo_cache
    if _geo_cache is None:
        try:
            _geo_cache = json.load(open(GEO_FILE))
        except Exception:
            _geo_cache = {}
    return _geo_cache


def _geo_save():
    try:
        tmp = GEO_FILE + ".tmp"
        json.dump(_geo_cache, open(tmp, "w"))
        os.replace(tmp, GEO_FILE)
    except Exception:
        pass


def geoip(ip):
    """Anggaran lokasi (city-level) drpd IP awam guna geoIP pihak ketiga (ip-api.com) — bukan GPS,
    tiada apa2 dikumpul drpd app. IP peranti memang dah direkod (medan 'ip' sedia ada); fungsi ni
    cuma cari kasar kedudukan IP tu utk paparan peta, dengan cache supaya tak query berulang-ulang."""
    if not ip or PRIV_IP_RX.match(ip):
        return None
    with _geo_lock:
        c = _geo_load()
        hit = c.get(ip)
        if hit and (time.time() - hit.get("_t", 0)) < 14 * 86400:
            return hit or None
        try:
            raw = http_get("http://ip-api.com/json/%s?fields=status,lat,lon,city,country" % urllib.parse.quote(ip, safe=""), timeout=4)
            j = json.loads(raw)
        except Exception:
            j = {}
        if j.get("status") == "success" and j.get("lat") is not None:
            hit = {"lat": j["lat"], "lon": j["lon"], "city": j.get("city", ""), "country": j.get("country", ""), "_t": time.time()}
        else:
            hit = {"_t": time.time()}
        c[ip] = hit
        _geo_save()
        return hit if "lat" in hit else None


def yt_ctx():
    return {"client": {"clientName": "WEB", "clientVersion": "2.20250101.00.00", "hl": "en", "gl": "MY"}}


def yt_api(endpoint, payload):
    body = json.dumps(dict(payload, context=yt_ctx())).encode()
    raw = http_get("https://www.youtube.com/youtubei/v1/%s?prettyPrint=false&key=%s" % (endpoint, YT_KEY), 9, 4_000_000, body,
                   {"Content-Type": "application/json", "Origin": "https://www.youtube.com",
                    "X-Youtube-Client-Name": "1", "X-Youtube-Client-Version": "2.20250101.00.00"})
    return json.loads(raw)


def ytdlp_flat(target, timeout):
    exe = shutil.which("yt-dlp")
    if not exe:
        return []
    try:
        out = subprocess.run([exe, "--flat-playlist", "-J", target], capture_output=True, timeout=timeout)
        j = json.loads(out.stdout.decode("utf-8", "replace"))
    except Exception:
        return []
    res = []
    for e in j.get("entries", []):
        if ID_RX.match(str(e.get("id", ""))):
            d = int(e.get("duration") or 0)
            res.append({"id": e["id"], "title": str(e.get("title", ""))[:150], "by": str(e.get("uploader") or "")[:60],
                        "dur": ("%d:%02d" % (d // 60, d % 60)) if d else ""})
    return res


def initial_data(htm):
    m = re.search(r"var ytInitialData\s*=\s*(\{.*?\});\s*</script>", htm, re.S)
    if not m:
        return None
    try:
        return json.loads(m.group(1))
    except ValueError:
        return None


def walk(o, key, out):
    if isinstance(o, dict):
        for k, v in o.items():
            if k == key and isinstance(v, dict):
                out.append(v)
            else:
                walk(v, key, out)
    elif isinstance(o, list):
        for v in o:
            walk(v, key, out)


def txt(x):
    if not isinstance(x, dict):
        return ""
    if x.get("simpleText"):
        return str(x["simpleText"])
    r = x.get("runs")
    if isinstance(r, list):
        return "".join(str(i.get("text", "")) for i in r if isinstance(i, dict))
    return ""


def parse_videos(data, key="videoRenderer", limit=15):
    vs = []
    walk(data, key, vs)
    out, seen = [], set()
    for v in vs:
        vid = v.get("videoId")
        if not isinstance(vid, str) or not re.fullmatch(r"[A-Za-z0-9_-]{11}", vid) or vid in seen:
            continue
        dur = txt(v.get("lengthText"))
        if not dur:
            continue  # siaran langsung / tiada tempoh
        seen.add(vid)
        by = txt(v.get("ownerText") or v.get("shortBylineText") or v.get("longBylineText"))
        out.append({"id": vid, "title": txt(v.get("title"))[:150] or vid, "by": by[:60], "dur": dur})
        if len(out) >= limit:
            break
    return out


def yt_search(q, limit=15):
    """Cari video: API dalaman YouTube, kemudian halaman carian, kemudian yt-dlp kalau ada."""
    q = q.strip()[:120]
    if not q:
        return []
    try:
        vs = parse_videos(yt_api("search", {"query": q, "params": "EgIQAQ=="}), "videoRenderer", limit)
        if vs:
            return vs
    except Exception:
        pass
    try:
        u = "https://www.youtube.com/results?search_query=" + urllib.parse.quote(q) + "&sp=EgIQAQ%3D%3D&hl=en"
        d = initial_data(http_get(u))
        vs = parse_videos(d, "videoRenderer", limit) if d else []
        if vs:
            return vs
    except Exception:
        pass
    return ytdlp_flat("ytsearch%d:%s" % (limit, q), 40)[:limit]


def yt_playlist(lid, limit=50):
    try:
        vs = parse_videos(yt_api("browse", {"browseId": "VL" + lid}), "playlistVideoRenderer", limit)
        if vs:
            return vs
    except Exception:
        pass
    try:
        d = initial_data(http_get("https://www.youtube.com/playlist?list=" + urllib.parse.quote(lid) + "&hl=en"))
        vs = parse_videos(d, "playlistVideoRenderer", limit) if d else []
        if vs:
            return vs
    except Exception:
        pass
    return ytdlp_flat("https://www.youtube.com/playlist?list=" + lid, 60)[:limit]


def yt_title(vid):
    try:
        q = "https://www.youtube.com/oembed?format=json&url=" + urllib.parse.quote("https://www.youtube.com/watch?v=" + vid, safe="")
        return json.loads(http_get(q, 5, 100000)).get("title", "")[:150]
    except Exception:
        return ""


YT_ID = re.compile(r"(?:[?&]v=|youtu\.be/|shorts/|embed/|live/)([A-Za-z0-9_-]{11})")


def classify(line):
    s = line.strip()
    if not s:
        return None
    m = YT_ID.search(s)
    if m:
        return ("yt", m.group(1))
    if "youtu" in s:
        p = re.search(r"[?&]list=([A-Za-z0-9_-]{10,})", s)
        if p:
            return ("pl", p.group(1))
    if re.fullmatch(r"[A-Za-z0-9_-]{11}", s) and re.search(r"[0-9_-]", s):
        return ("yt", s)
    if s.startswith(("http://", "https://")):
        return ("url", s)
    return ("q", s)


def name_of_url(u):
    p = urllib.parse.unquote(urllib.parse.urlparse(u).path.rsplit("/", 1)[-1])
    return os.path.splitext(p)[0][:80] or "Lagu"


def songs_from_lines(text, room):
    """Tukar baris pautan / nama kepada senarai lagu (paling banyak [room])."""
    items = []
    for line in text.splitlines()[:30]:
        c = classify(line)
        if c:
            items.append(c)
    out = []
    with ThreadPoolExecutor(6) as ex:
        futs = []
        for kind, val in items:
            if kind == "yt":
                futs.append(("yt", val, ex.submit(yt_title, val)))
            elif kind == "pl":
                futs.append(("pl", val, ex.submit(yt_playlist, val)))
            elif kind == "q":
                futs.append(("q", val, ex.submit(yt_search, val, 1)))
            else:
                futs.append(("url", val, None))
        for kind, val, fut in futs:
            if kind == "yt":
                out.append({"type": "yt", "src": val, "title": fut.result() or val})
            elif kind == "pl":
                for v in fut.result():
                    out.append({"type": "yt", "src": v["id"], "title": v["title"]})
            elif kind == "q":
                r = fut.result()
                if r:
                    out.append({"type": "yt", "src": r[0]["id"], "title": r[0]["title"]})
            else:
                out.append({"type": "url", "src": val, "title": name_of_url(val)})
    return out[:room]


# ---------------------------------------------------------------- borang
def parse_form(ct, body):
    if ct.startswith("multipart/form-data"):
        msg = BytesParser(policy=HTTP).parsebytes(b"Content-Type: " + ct.encode() + b"\r\n\r\n" + body)
        out = {}
        for part in msg.iter_parts():
            name = part.get_param("name", header="content-disposition")
            if not name:
                continue
            fn = part.get_filename()
            data = part.get_payload(decode=True) or b""
            val = (fn, data) if fn is not None else data.decode("utf-8", "replace")
            out.setdefault(name, []).append(val)
        return out
    q = urllib.parse.parse_qs(body.decode("utf-8", "replace"), keep_blank_values=True)
    return {k: list(v) for k, v in q.items()}


def one(f, k, d=""):
    v = f.get(k)
    return v[0] if v else d


# ---------------------------------------------------------------- HTML
CSS = """body{margin:0;background:#0b0805;color:#ffd9a0;font:16px/1.5 system-ui,sans-serif}
main{max-width:560px;margin:0 auto;padding:16px}h1{font-size:22px;color:#ffb347;margin:0}
h2{font-size:17px;color:#ffb347;margin:22px 0 8px}.s{color:#c79a57;font-size:14px;margin:4px 0 0}
.card{background:#181108;border:1px solid #4a3418;border-radius:12px;padding:12px;margin-top:10px}
select,input[type=text],input[type=password],textarea,input[type=file]{width:100%;box-sizing:border-box;padding:12px;border-radius:10px;border:1px solid #4a3418;background:#120d06;color:#ffd9a0;font-size:16px}
textarea{min-height:110px}button{padding:11px 14px;border:0;border-radius:10px;background:#ffb347;color:#0b0805;font-size:15px;font-weight:700;margin-top:10px}
button.x{background:#6b2a1a;color:#ffd9a0;margin:0}button.g{background:#2b1e0f;color:#ffd9a0;border:1px solid #4a3418;margin:0;padding:8px 11px}
.r{display:flex;gap:8px;align-items:center;padding:8px 0;border-top:1px solid #2b1e0f}.r:first-child{border-top:0}
.i{width:24px;color:#c79a57}.t{flex:1;min-width:0}.t b{display:block;overflow:hidden;text-overflow:ellipsis;white-space:nowrap}
.t small{color:#c79a57}.b{display:flex;gap:6px}.m{background:#2a1d0e;border:1px solid #8a6a3a;padding:10px 12px;border-radius:10px;margin-top:12px}
.lg{float:right;font-size:14px}.lg a{color:#c79a57;text-decoration:none;margin-left:10px}
a.nv{display:inline-block;margin-top:12px;margin-right:14px;color:#ffb347;font-weight:700;text-decoration:none}
.bd{display:inline-block;padding:2px 8px;border-radius:8px;font-size:12px;font-weight:700;margin-right:6px;background:#2b1e0f;color:#c79a57}
.bd.rt{background:#7a4a10;color:#ffe0a8}.bd.bl{background:#8a2a1a;color:#ffe0d8}.bd.nw{background:#1f4a2a;color:#d8ffe0}
a.fl{color:#c79a57;margin-right:12px}a.fl.on{color:#ffb347;font-weight:700}
.nt{white-space:pre-wrap;word-break:break-word;color:#ffd9a0}
img{width:64px;height:48px;border-radius:6px;object-fit:cover;background:#2b1e0f}label.c{display:flex;gap:10px;align-items:center;margin:8px 0}
label.c input{width:20px;height:20px}.row2{display:flex;gap:8px}.row2 input{flex:1}.row2 button{margin-top:0}"""


def page(lang, body, authed=False, path="/admin", tk="title", sk="sub"):
    t = T[lang]
    other = "en" if lang == "ms" else "ms"
    top = '<div class="lg"><a href="%s?l=%s">%s</a>%s</div>' % (
        path, other, "English" if lang == "ms" else "Bahasa Melayu",
        ('<a href="/logout">%s</a>' % esc(t["logout"])) if authed else "")
    return ('<!doctype html><html lang="%s"><head><meta charset="utf-8">'
            '<meta name="viewport" content="width=device-width,initial-scale=1"><title>%s</title><style>%s</style></head>'
            '<body><main>%s<h1>%s</h1><p class="s">%s</p>%s</main></body></html>') % (
        lang, esc(t[tk]), CSS, top, esc(t[tk]), esc(t[sk]), body)


def navbar(lang, cur):
    t = T[lang]
    items = (("songs", "/admin", t["nav_songs"]), ("notes", "/admin/nota", t["nav_notes"]), ("dev", "/admin/dev", t["nav_dev"]))
    return "".join('<a class="nv" href="%s"%s>%s</a>' % (u, ' style="color:#ffd9a0"' if k == cur else "", esc(n)) for k, u, n in items if k != cur)


def msg_text(lang, code, n):
    t = T[lang]
    if code == "added":
        return "%s %s" % (n, t["m_added"])
    if code == "nadded":
        return "%s %s" % (n, t["m_nadded"])
    return t.get("m_" + code, "")


def login_html(lang, m=""):
    t = T[lang]
    return page(lang, ('<div class="m">%s</div>' % esc(m) if m else "") +
                '<form class="card" method="post" action="/login"><label>%s</label>'
                '<input type="password" name="password" autocomplete="current-password" required autofocus>'
                '<button type="submit">%s</button></form>' % (esc(t["pass"]), esc(t["login"])))


def kind_label(lang, s):
    t = T[lang]
    return {"yt": t["yt"], "url": t["url"], "search": t["search_t"]}.get(s["type"], s["type"])


def dash_html(lang, st, q="", results=None, m=""):
    t = T[lang]
    h = []
    h.append(navbar(lang, "songs"))
    if m:
        h.append('<div class="m">%s</div>' % esc(m))
    h.append('<div class="card"><b>%s:</b> %s &middot; %d %s &middot; %s %d</div>' % (
        esc(t["now"]), esc(t["on"] if st["on"] and st["songs"] else t["off"]), len(st["songs"]), esc(t["n_songs"]),
        esc(t["ver"]), st["v"]))
    # senarai
    h.append("<h2>%s</h2>" % esc(t["playlist"]))
    h.append('<form class="card" method="post" action="/do"><input type="hidden" name="flags" value="1">')
    if not st["songs"]:
        h.append('<p class="s">%s</p>' % esc(t["empty"]))
    for i, s in enumerate(st["songs"]):
        label = s["title"] or s["src"]
        h.append('<div class="r"><div class="i">%d</div><div class="t"><b>%s</b><small>%s</small></div><div class="b">'
                 '<button class="g" name="a" value="up:%d" title="%s">&uarr;</button>'
                 '<button class="g" name="a" value="down:%d" title="%s">&darr;</button>'
                 '<button class="x" name="a" value="del:%d">%s</button></div></div>' % (
                     i + 1, esc(label), esc(kind_label(lang, s)), i, esc(t["up"]), i, esc(t["down"]), i, esc(t["del"])))
    h.append('<label class="c"><input type="checkbox" name="aktif" value="1"%s>%s</label>' % (" checked" if st["on"] else "", esc(t["active"])))
    h.append('<label class="c"><input type="checkbox" name="ulang" value="1"%s>%s</label>' % (" checked" if st["loop"] else "", esc(t["loop"])))
    h.append('<label class="c"><input type="checkbox" name="rawak" value="1"%s>%s</label>' % (" checked" if st["shuffle"] else "", esc(t["shuffle"])))
    h.append('<label class="c"><input type="checkbox" name="muat" value="1"%s>%s</label>' % (" checked" if st["dl"] else "", esc(t["dl"])))
    h.append('<button type="submit" name="a" value="set">%s</button> ' % esc(t["save"]))
    if st["songs"]:
        h.append('<button class="x" style="margin-top:10px" type="submit" name="a" value="clear" onclick="return confirm(\'%s\')">%s</button>' % (
            esc(t["sure"]).replace("'", ""), esc(t["clear"])))
    h.append("</form>")
    # cari
    h.append("<h2>%s</h2>" % esc(t["search"]))
    h.append('<form class="card" method="get" action="/admin"><div class="row2"><input type="text" name="q" value="%s" placeholder="%s">'
             '<button type="submit">%s</button></div></form>' % (esc(q), esc(t["search_ph"]), esc(t["search_btn"])))
    if q:
        h.append("<h2>%s</h2>" % esc(t["results"]))
        if not results:
            h.append('<div class="card s">%s</div>' % esc(t["no_results"]))
        else:
            h.append('<form class="card" method="post" action="/do"><input type="hidden" name="a" value="add">')
            for v in results:
                h.append('<label class="r"><input type="checkbox" name="pick" value="%s" style="width:22px;height:22px">'
                         '<img loading="lazy" src="https://i.ytimg.com/vi/%s/default.jpg" alt=""><span class="t"><b>%s</b>'
                         '<small>%s &middot; %s</small></span><input type="hidden" name="t_%s" value="%s"></label>' % (
                             esc(v["id"]), esc(v["id"]), esc(v["title"]), esc(v["by"]), esc(v["dur"]), esc(v["id"]), esc(v["title"])))
            h.append('<button type="submit">%s</button></form>' % esc(t["pick_add"]))
    # pautan
    h.append("<h2>%s</h2>" % esc(t["links"]))
    h.append('<form class="card" method="post" action="/do"><input type="hidden" name="a" value="addlinks">'
             '<textarea name="links" placeholder="%s"></textarea><button type="submit">%s</button></form>' % (esc(t["links_ph"]), esc(t["add"])))
    # upload
    h.append("<h2>%s</h2>" % esc(t["upload"]))
    h.append('<form class="card" method="post" action="/do" enctype="multipart/form-data"><input type="hidden" name="a" value="upload">'
             '<input type="file" name="fail" accept="audio/*" required><button type="submit">%s</button></form>' % esc(t["upload_btn"]))
    return page(lang, "".join(h), True)


def ago(lang, sec):
    t = T[lang]
    if sec < 90:
        return t["d_never"]
    if sec < 3600 * 2:
        return "%d %s" % (sec // 60, t["d_min"])
    if sec < 86400 * 2:
        return "%d %s" % (sec // 3600, t["d_hour"])
    return "%d %s" % (sec // 86400, t["d_day"])


def dev_html(lang, filt="all", m=""):
    t = T[lang]
    now = int(time.time())
    with lock:
        items = [dict(e, id=k) for k, e in devs.items()]
    n_root = sum(1 for e in items if e["x"] in (1, 2))
    n_blk = sum(1 for e in items if blocked(e))
    if filt == "root":
        items = [e for e in items if e["x"] in (1, 2)]
    elif filt == "blk":
        items = [e for e in items if blocked(e)]
    elif filt == "tool":
        items = [e for e in items if e["k"]]
    items.sort(key=lambda e: -e["ls"])
    geo_pts = []
    for e in items[:300]:
        g = geoip(e["ip"]) if e["ip"] else None
        if g:
            ttl = " ".join(x for x in (e["b"], e["m"]) if x) or e["id"][:8]
            geo_pts.append({"lat": g["lat"], "lon": g["lon"], "t": ttl, "c": g.get("city") or g.get("country") or ""})
    h = [navbar(lang, "dev")]
    if m:
        h.append('<div class="m">%s</div>' % esc(m))
    h.append('<div class="card"><b>%s:</b> %d &middot; <b>%s:</b> %d &middot; <b>%s:</b> %d</div>' % (
        esc(t["d_total"]), len(devs), esc(t["d_root"]), n_root, esc(t["d_blk"]), n_blk))
    if geo_pts:
        h.append('<div class="card s">%s</div><div id="dmap" class="card" style="height:260px;padding:0;overflow:hidden"></div>'
                  '<link rel="stylesheet" href="https://unpkg.com/leaflet@1.9.4/dist/leaflet.css">'
                  '<script src="https://unpkg.com/leaflet@1.9.4/dist/leaflet.js"></script>'
                  '<script>(function(){var pts=%s;var m0=L.map("dmap").setView([pts[0].lat,pts[0].lon],4);'
                  'L.tileLayer("https://{s}.tile.openstreetmap.org/{z}/{x}/{y}.png",{maxZoom:18,attribution:"&copy; OpenStreetMap"}).addTo(m0);'
                  'var grp=[];pts.forEach(function(p){var mk=L.marker([p.lat,p.lon]).addTo(m0).bindPopup(p.t+(p.c?(" &middot; "+p.c):""));grp.push(mk);});'
                  'if(grp.length>1){m0.fitBounds(L.featureGroup(grp).getBounds().pad(0.3));}'
                  '})();</script>' % (esc(t["d_map"]), json.dumps(geo_pts)))
    sel = lambda v: " selected" if cfg["pol"] == v else ""
    h.append('<form class="card" method="post" action="/devdo"><input type="hidden" name="a" value="cfg"><b>%s</b>'
             '<label class="c"><input type="checkbox" name="rd" value="1"%s>%s</label><label>%s</label>'
             '<select name="pol"><option value="allow"%s>%s</option><option value="root"%s>%s</option><option value="maybe"%s>%s</option></select>'
             '<p class="s">%s</p><button type="submit">%s</button></form>' % (
                 esc(t["d_cfg"]), " checked" if cfg["rd"] else "", esc(t["d_rd"]), esc(t["d_pol"]),
                 sel("allow"), esc(t["d_pol_allow"]), sel("root"), esc(t["d_pol_root"]), sel("maybe"), esc(t["d_pol_maybe"]),
                 esc(t["d_pol_note"]), esc(t["d_save"])))
    h.append('<p>%s</p>' % "".join('<a class="fl%s" href="/admin/dev?f=%s">%s</a>' % (" on" if filt == k else "", k, esc(t[lbl]))
                                    for k, lbl in (("all", "d_f_all"), ("root", "d_f_root"), ("blk", "d_f_blk"), ("tool", "d_f_tool"))))
    if not items:
        h.append('<div class="card s">%s</div>' % esc(t["d_empty"]))
    for e in items[:300]:
        title = " ".join(x for x in (e["b"], e["m"]) if x) or "?"
        sub = ("Android %s" % e["r"]) if e["r"] else ""
        badges = ""
        isb = blocked(e)
        if isb:
            badges += '<span class="bd bl">%s%s</span>' % (esc(t["d_blocked"]), (" (%s)" % esc(t["d_by_pol"])) if e["ov"] == 0 else "")
        elif e["ov"] == 2:
            badges += '<span class="bd nw">%s</span>' % esc(t["d_allowed"])
        if e["x"] == 3:
            badges += '<span class="bd">%s</span>' % esc(t["d_root_off"])
        elif e["x"] == 2:
            badges += '<span class="bd rt">%s</span>' % esc(t["d_root_yes"])
        elif e["x"] == 1:
            badges += '<span class="bd rt">%s</span>' % esc(t["d_root_maybe"])
        else:
            badges += '<span class="bd">%s</span>' % esc(t["d_root_no"])
        for bit, key in ((1, "d_k_mg"), (2, "d_k_ks"), (4, "d_k_ap"), (64, "d_k_su")):
            if e["k"] & bit:
                badges += '<span class="bd rt">%s</span>' % esc(t[key])
        for bit, key in ((8, "d_k_usb"), (32, "d_k_wd"), (16, "d_k_dev")):
            if e["k"] & bit:
                badges += '<span class="bd">%s</span>' % esc(t[key])
        if now - e["fs"] < 86400:
            badges += '<span class="bd nw">%s</span>' % esc(t["d_new"])
        names = dev_names(e)
        acc = ('<br><small>%s: %s</small>' % (esc(t["d_acc"]), esc(", ".join(names)))) if names else ""
        extra2 = []
        if e["t"]:
            extra2.append("%s: %s" % (esc(t["d_telco"]), esc(e["t"])))
        if e["ip"]:
            extra2.append("%s: %s" % (esc(t["d_ip"]), esc(e["ip"])))
        if e.get("ah"):
            extra2.append("%s: %s" % (esc(t["d_using"]), esc(e["ah"])))
        if e["bt"] >= 0:
            extra2.append("%s: %d%%" % (esc(t["d_bat"]), e["bt"]))
        extra2.append("%s: %s" % (esc(t["d_loc"]), esc(t["d_loc_on"] if e["lo"] else t["d_loc_off"])))
        if e["cc"]:
            extra2.append(esc(e["cc"].upper()))
        acc += ("<br><small>%s</small>" % " &middot; ".join(extra2)) if extra2 else ""
        btn = ('<button class="g" name="a" value="allow:%s">%s</button>' % (e["id"], esc(t["d_allow"]))) if isb else (
            '<button class="x" name="a" value="block:%s" onclick="return confirm(\'%s\')">%s</button>' % (
                e["id"], esc(t["d_sure_block"]).replace("'", ""), esc(t["d_block"])))
        if e["ov"] != 0:
            btn += ' <button class="g" name="a" value="reset:%s">%s</button>' % (e["id"], esc(t["d_reset"]))
        h.append('<form class="card" method="post" action="/devdo"><div><b>%s</b> <small>%s</small></div><div style="margin:6px 0">%s</div>'
                 '<small>%s: %s &middot; %s: %s &middot; %s %s</small>%s<div class="b" style="margin-top:10px">%s '
                 '<button class="g" name="a" value="del:%s" onclick="return confirm(\'%s\')">%s</button></div></form>' % (
                     esc(title), esc(sub), badges, esc(t["d_first"]), esc(time.strftime("%Y-%m-%d", time.localtime(e["fs"]))),
                     esc(t["d_last"]), esc(ago(lang, now - e["ls"])), esc(t["d_app"]), esc(e["v"]), acc, btn,
                     e["id"], esc(t["d_sure_del"]).replace("'", ""), esc(t["d_del"])))
    return page(lang, "".join(h), True, "/admin/dev", "dtitle", "dsub")


def media_html(t, img, ik):
    if not img:
        return ""
    if ik == "v":
        return '<div><a class="nv" style="margin:4px 0 0" href="%s">&#9654; %s</a></div>' % (esc(img), esc(t["n_watch"]))
    return '<div><img loading="lazy" src="%s" alt="" style="width:120px;height:90px;margin-top:4px"></div>' % esc(img)


def sound_html(t, snd):
    if not snd:
        return ""
    return '<div><audio controls preload="none" style="width:100%%;height:32px;margin-top:4px" src="%s"></audio></div>' % esc(snd)


def nota_html(lang, d, m="", pairs=None, prefill_u=""):
    t = T[lang]
    h = [navbar(lang, "notes")]
    if m:
        h.append('<div class="m">%s</div>' % esc(m))
    a = d["all"]
    h.append("<h2>%s</h2>" % esc(t["n_all"]))
    h.append('<form class="card" method="post" action="/nota" enctype="multipart/form-data"><input type="hidden" name="a" value="all">'
             '<textarea name="t" maxlength="%d" placeholder="%s">%s</textarea>' % (
                 MAX_NOTE_LEN, esc(t["n_all_ph"]), esc(a["t"]) if a else ""))
    h.append(media_html(t, a["img"], a["ik"]) if a else "")
    h.append('<label>%s</label><input type="file" name="f" accept="image/*,video/*">' % esc(t["n_media"]))
    if a and a["img"]:
        h.append('<label class="c"><input type="checkbox" name="rmimg" value="1">%s</label>' % esc(t["n_rmimg"]))
    h.append(sound_html(t, a["snd"]) if a else "")
    h.append('<label>%s</label><input type="file" name="sf" accept="audio/*">' % esc(t["n_sound"]))
    if a and a["snd"]:
        h.append('<label class="c"><input type="checkbox" name="rmsnd" value="1">%s</label>' % esc(t["n_rmsnd"]))
    h.append('<button type="submit">%s</button></form>' % esc(t["n_save"]))
    h.append("<h2>%s</h2>" % esc(t["n_one"]))
    h.append('<form class="card" method="post" action="/nota" enctype="multipart/form-data"><input type="hidden" name="a" value="add">'
             '<label>%s</label><textarea name="u" placeholder="%s" required>%s</textarea>'
             '<label>%s</label><textarea name="t" maxlength="%d" placeholder="%s"></textarea>'
             '<label>%s</label><input type="date" name="x" style="width:100%%;box-sizing:border-box;padding:12px;border-radius:10px;'
             'border:1px solid #4a3418;background:#120d06;color:#ffd9a0;font-size:16px">'
             '<label>%s</label><input type="file" name="f" accept="image/*,video/*">'
             '<label class="c"><input type="checkbox" name="rmimg" value="1">%s</label>'
             '<label>%s</label><input type="file" name="sf" accept="audio/*">'
             '<label class="c"><input type="checkbox" name="rmsnd" value="1">%s</label>'
             '<button type="submit">%s</button></form>' % (
                 esc(t["n_uuid"]), esc(t["n_uuid_ph"]), esc(prefill_u), esc(t["n_text"]), MAX_NOTE_LEN, esc(t["n_text_ph"]),
                 esc(t["n_exp"]), esc(t["n_media"]), esc(t["n_rmimg"]), esc(t["n_sound"]), esc(t["n_rmsnd"]), esc(t["n_send"])))
    h.append('<p class="s">%s <b>%d</b></p>' % (esc(t["n_auto"]), len(xray_exp())))
    h.append("<h2>%s</h2>" % esc(t["n_scan"]))
    h.append('<form class="card" method="post" action="/nota"><input type="hidden" name="a" value="scan">'
             '<textarea name="raw" placeholder="%s"></textarea><button type="submit">%s</button></form>' % (
                 esc(t["n_scan_ph"]), esc(t["n_scan_btn"])))
    if pairs is not None:
        if not pairs:
            h.append('<div class="card s">%s</div>' % esc(t["n_scan_none"]))
        else:
            h.append('<div class="card"><b>%s</b><br>' % esc(t["n_scan_res"]))
            for name, date, uuid in pairs:
                label = ((esc(name) + " &middot; ") if name else "") + esc(uuid[:8]) + "&hellip;" + esc(uuid[-4:]) + (
                    " (%s)" % esc(date) if date else "")
                h.append('<div><a href="/admin/nota?u=%s&n=%s">%s</a></div>' % (esc(uuid), esc(name), label))
            h.append("</div>")
    h.append("<h2>%s (%d)</h2>" % (esc(t["n_list"]), len(d["list"])))
    h.append('<form class="card" method="post" action="/nota">')
    if not d["list"]:
        h.append('<p class="s">%s</p>' % esc(t["n_empty"]))
    for e in sorted(d["list"], key=lambda x: -x["ts"]):
        who = (esc(e["n"]) + " &middot; " if e["n"] else "") + esc(e["u"][:8]) + "&hellip;" + esc(e["u"][-4:])
        extra = ('<br><small>%s: %s</small>' % (esc(t["n_exp_is"]), esc(e["x"]))) if e["x"] else ""
        imgbtn = ('<button class="g" name="a" value="delimg:%s">%s</button>' % (esc(e["h"]), esc(t["n_rmimg_btn"]))) if e["img"] else ""
        sndbtn = ('<button class="g" name="a" value="delsnd:%s">%s</button>' % (esc(e["h"]), esc(t["n_rmsnd_btn"]))) if e["snd"] else ""
        h.append('<div class="r"><div class="t"><b>%s</b><span class="nt">%s</span>%s%s%s</div><div class="b">%s%s'
                 '<button class="x" name="a" value="del:%s">%s</button></div></div>' % (
                     who, esc(e["t"]), extra, media_html(t, e["img"], e["ik"]), sound_html(t, e["snd"]), imgbtn, sndbtn, esc(e["h"]), esc(t["n_rm"])))
    if d["list"]:
        h.append('<button class="x" style="margin-top:10px" type="submit" name="a" value="clear" onclick="return confirm(\'%s\')">%s</button>' % (
            esc(t["n_sure"]).replace("'", ""), esc(t["n_clear"])))
    h.append("</form>")
    return page(lang, "".join(h), True, "/admin/nota", "ntitle", "nsub")


# ---------------------------------------------------------------- pelayan
class H(BaseHTTPRequestHandler):
    server_version = "kl"
    timeout = 60

    def log_message(self, *a):
        pass

    def _cookies(self):
        try:
            return SimpleCookie(self.headers.get("Cookie", ""))
        except Exception:
            return SimpleCookie()

    def _lang(self):
        l = self._cookies().get("l")
        return l.value if l and l.value in T else "ms"

    def _authed(self):
        c = self._cookies().get("kl")
        if not c:
            return False
        exp = sessions.get(c.value)
        return bool(exp and exp > time.time())

    def _send(self, code, body, ctype="text/html; charset=utf-8", extra=None, cookies=None):
        if isinstance(body, str):
            body = body.encode()
        self.send_response(code)
        self.send_header("Content-Type", ctype)
        self.send_header("Content-Length", str(len(body)))
        self.send_header("Cache-Control", "no-store")
        for k, v in (extra or {}).items():
            self.send_header(k, v)
        for ck in (cookies or []):
            self.send_header("Set-Cookie", ck)
        self.end_headers()
        if self.command != "HEAD":
            self.wfile.write(body)

    def _redirect(self, loc, cookies=None):
        self._send(303, "", extra={"Location": loc}, cookies=cookies)

    def _ck(self, name, val, age=43200):
        s = "%s=%s; Path=/; Max-Age=%d; SameSite=Strict; HttpOnly" % (name, val, age)
        return s + ("; Secure" if USE_TLS else "")

    def do_HEAD(self):
        self.do_GET()

    def do_GET(self):
        u = urllib.parse.urlparse(self.path)
        path = u.path
        qs = urllib.parse.parse_qs(u.query)
        if path == "/lagu.json":
            d = json.dumps(self._public(), ensure_ascii=False)
            return self._send(200, d, "application/json", {"Access-Control-Allow-Origin": "*"})
        if path == "/nota":
            hs = ((qs.get("h") or [""])[0])[:1500].split(",")[:40]
            d = json.dumps(nota_for([x.strip().lower() for x in hs]), ensure_ascii=False)
            return self._send(200, d, "application/json", {"Access-Control-Allow-Origin": "*"})
        if path.startswith("/f/"):
            return self._file(path[3:])
        if path == "/nonce":
            return self._nonce()
        if path == "/logout":
            c = self._cookies().get("kl")
            if c:
                sessions.pop(c.value, None)
            return self._redirect("/admin", [self._ck("kl", "", 0)])
        if path == "/admin/dev":
            lang = self._lang()
            cks = []
            if qs.get("l") and qs["l"][0] in T:
                lang = qs["l"][0]
                cks.append(self._ck("l", lang, 31536000))
            if not self._authed():
                return self._send(200, login_html(lang), cookies=cks)
            m = ""
            if qs.get("m"):
                m = msg_text(lang, qs["m"][0], "0")
            filt = (qs.get("f") or ["all"])[0]
            return self._send(200, dev_html(lang, filt if filt in ("all", "root", "blk", "tool") else "all", m), cookies=cks)
        if path == "/admin/nota":
            lang = self._lang()
            cks = []
            if qs.get("l") and qs["l"][0] in T:
                lang = qs["l"][0]
                cks.append(self._ck("l", lang, 31536000))
            if not self._authed():
                return self._send(200, login_html(lang), cookies=cks)
            m = ""
            if qs.get("m"):
                n = (qs.get("n") or ["0"])[0]
                m = msg_text(lang, qs["m"][0], n if n.isdigit() else "0")
            u = (qs.get("u") or [""])[0].strip()[:80]
            nm = (qs.get("n") or [""])[0].strip()[:40] if u else ""
            prefill = ("%s %s" % (u, nm)).strip() if UU_RX.match(u) else ""
            with lock:
                d = nload()
            return self._send(200, nota_html(lang, d, m, prefill_u=prefill), cookies=cks)
        if path in ("/", "/admin"):
            lang = self._lang()
            cks = []
            if qs.get("l") and qs["l"][0] in T:
                lang = qs["l"][0]
                cks.append(self._ck("l", lang, 31536000))
            if not self._authed():
                return self._send(200, login_html(lang), cookies=cks)
            q = (qs.get("q") or [""])[0].strip()[:100]
            results = yt_search(q) if q else None
            m = ""
            if qs.get("m"):
                n = (qs.get("n") or ["0"])[0]
                m = msg_text(lang, qs["m"][0], n if n.isdigit() else "0")
            with lock:
                st = load()
            return self._send(200, dash_html(lang, st, q, results, m), cookies=cks)
        self._send(404, "tiada")

    def _public(self):
        try:
            return json.load(open(SONG_FILE))
        except Exception:
            d = blank()
            d.update(type="yt", src="", title="")
            return d

    def _file(self, name):
        if not re.fullmatch(r"[A-Za-z0-9._-]{1,80}", name):
            return self._send(404, "tiada")
        p = os.path.join(FILES, name)
        if not os.path.isfile(p):
            return self._send(404, "tiada")
        size = os.path.getsize(p)
        start, end, code = 0, size - 1, 200
        rng = self.headers.get("Range")
        if rng:
            m = re.fullmatch(r"bytes=(\d*)-(\d*)", rng.strip())
            if m:
                a, b = m.groups()
                if a == "" and b != "":
                    start = max(0, size - int(b))
                else:
                    start = int(a or 0)
                    if b != "":
                        end = min(int(b), size - 1)
                if start > end or start >= size:
                    self.send_response(416)
                    self.send_header("Content-Range", "bytes */%d" % size)
                    self.send_header("Content-Length", "0")
                    self.end_headers()
                    return
                code = 206
        self.send_response(code)
        self.send_header("Content-Type", mimetypes.guess_type(p)[0] or "audio/mpeg")
        self.send_header("Accept-Ranges", "bytes")
        self.send_header("Cache-Control", "public, max-age=86400")
        self.send_header("Content-Length", str(end - start + 1))
        if code == 206:
            self.send_header("Content-Range", "bytes %d-%d/%d" % (start, end, size))
        self.end_headers()
        if self.command == "HEAD":
            return
        with open(p, "rb") as f:
            f.seek(start)
            left = end - start + 1
            while left > 0:
                chunk = f.read(min(65536, left))
                if not chunk:
                    break
                self.wfile.write(chunk)
                left -= len(chunk)

    def _body(self, limit):
        try:
            n = int(self.headers.get("Content-Length", "0"))
        except ValueError:
            n = 0
        if n <= 0 or n > limit:
            return None
        return self.rfile.read(n)

    def do_POST(self):
        path = urllib.parse.urlparse(self.path).path
        lang = self._lang()
        if path == "/login":
            return self._login(lang)
        if path == "/auth":
            return self._auth()
        if path == "/dev":
            body = self._body(8192)
            if body is None:
                return self._send(400, "{}", "application/json")
            r = dev_report(parse_form(self.headers.get("Content-Type", ""), body), self.client_address[0])
            if r is None:
                return self._send(400, "{}", "application/json")
            return self._send(200, json.dumps(r), "application/json")
        if path == "/devdo":
            if not self._authed():
                return self._redirect("/admin")
            body = self._body(MAX_FORM)
            f = parse_form(self.headers.get("Content-Type", ""), body or b"")
            op, _, i = one(f, "a").partition(":")
            code = "dallowed"
            if op == "cfg":
                with lock:
                    cfg["rd"] = 1 if one(f, "rd") == "1" else 0
                    cfg["pol"] = one(f, "pol") if one(f, "pol") in ("allow", "root", "maybe") else "allow"
                    cfg_save()
                return self._redirect("/admin/dev?m=dcfg")
            with lock:
                e = devs.get(i) if ID32.match(i) else None
                if e is not None:
                    if op == "block":
                        e["ov"], code = 1, "dblocked"
                    elif op in ("allow", "unblock"):
                        e["ov"], code = 2, "dallowed"
                    elif op == "reset":
                        e["ov"], code = 0, "dreset"
                    elif op == "del":
                        devs.pop(i, None)
                        code = "ddeleted"
                    dev_dirty[0] = True
            dflush()
            return self._redirect("/admin/dev?m=%s" % code)
        if path == "/nota":
            if not self._authed():
                return self._redirect("/admin")
            ct = self.headers.get("Content-Type", "")
            body = self._body(MAX_UPLOAD if ct.startswith("multipart/") else MAX_SCAN)
            if body is None:
                return self._redirect("/admin/nota?m=nbad")
            f = parse_form(ct, body)
            a = one(f, "a")
            if a == "scan":
                lang = self._lang()
                pairs = parse_account_lines(one(f, "raw"))
                with lock:
                    d = nload()
                return self._send(200, nota_html(lang, d, "", pairs=pairs))

            def mkurl(name):
                host = self.headers.get("Host") or ("127.0.0.1:%d" % PORT)
                return "%s://%s/f/%s" % ("https" if USE_TLS else "http", host, name)

            with lock:
                d = nload()
                code, n = nact(d, f, a, mkurl)
                nsave(d)
            return self._redirect("/admin/nota?m=%s&n=%d" % (code, n))
        if path != "/do":
            return self._send(404, "tiada")
        if not self._authed():
            return self._redirect("/admin")
        ct = self.headers.get("Content-Type", "")
        body = self._body(MAX_UPLOAD if ct.startswith("multipart/") else MAX_FORM)
        if body is None:
            return self._redirect("/admin?m=toobig")
        f = parse_form(ct, body)
        a = one(f, "a")
        with lock:
            st = load()
            code, n = self._act(st, f, a)
            save(st)
        self._redirect("/admin?m=%s&n=%d" % (code, n))

    def _nonce(self):
        """Cabaran sekali guna (60 saat) untuk app Kancil menyemak password tanpa menghantarnya."""
        now = time.time()
        with lock:
            for k in [k for k, v in nonces.items() if v < now]:
                nonces.pop(k, None)
            if len(nonces) >= 500:
                return self._send(429, "{}", "application/json")
            n = secrets.token_hex(16)
            nonces[n] = now + 60
        self._send(200, json.dumps({"n": n}), "application/json")

    def _auth(self):
        """Semak jawapan HMAC (kunci = PBKDF2 password + nonce). Password tak pernah lalu rangkaian;
        pelayan bukti balik supaya app tahu ini panel sebenar, bukan pelayan palsu."""
        ip = self.client_address[0]
        now = time.time()
        with lock:
            recent = [t for t in fails.get(ip, []) if now - t < 600]
            fails[ip] = recent
            blocked = len(recent) >= 5
        if blocked:
            return self._send(429, '{"ok":false}', "application/json")
        f = parse_form(self.headers.get("Content-Type", ""), self._body(MAX_FORM) or b"")
        n = one(f, "n")
        r = one(f, "r")
        with lock:
            exp = nonces.pop(n, 0)
        try:
            real = open(PASS_FILE).read().strip()
        except OSError:
            real = ""
        ok = False
        key = b""
        if real and exp > now and re.fullmatch(r"[0-9a-f]{32}", n) and re.fullmatch(r"[0-9a-f]{64}", r):
            key = hashlib.pbkdf2_hmac("sha256", real.encode(), n.encode(), 100000, 32)
            ok = hmac.compare_digest(hmac.new(key, n.encode(), "sha256").hexdigest(), r)
        if not ok:
            with lock:
                fails.setdefault(ip, []).append(now)
            time.sleep(1.0)
            return self._send(403, '{"ok":false}', "application/json")
        proof = hmac.new(key, ("srv" + n).encode(), "sha256").hexdigest()
        self._send(200, json.dumps({"ok": True, "p": proof}), "application/json")

    def _login(self, lang):
        ip = self.client_address[0]
        now = time.time()
        with lock:
            recent = [t for t in fails.get(ip, []) if now - t < 600]
            fails[ip] = recent
            blocked = len(recent) >= 5
        if blocked:
            return self._send(429, login_html(lang, T[lang]["m_many"]))
        body = self._body(MAX_FORM)
        f = parse_form(self.headers.get("Content-Type", ""), body or b"")
        pw = one(f, "password")
        try:
            real = open(PASS_FILE).read().strip()
        except OSError:
            real = ""
        if not real or not hmac.compare_digest(pw.encode(), real.encode()):
            with lock:
                fails.setdefault(ip, []).append(now)
            time.sleep(1.5)
            return self._send(403, login_html(lang, T[lang]["m_wrong"]))
        tok = secrets.token_hex(24)
        with lock:
            for k in [k for k, v in sessions.items() if v < now]:
                sessions.pop(k, None)
            sessions[tok] = now + 43200
        self._redirect("/admin", [self._ck("kl", tok)])

    def _act(self, st, f, a):
        """Ubah [st] ikut tindakan [a]. Pulangkan (kod mesej, bilangan)."""
        if one(f, "flags"):
            st["on"] = one(f, "aktif") == "1"
            st["loop"] = one(f, "ulang") == "1"
            st["shuffle"] = one(f, "rawak") == "1"
            st["dl"] = one(f, "muat") == "1"
        songs = st["songs"]
        code, n = "saved", 0
        if ":" in a:
            op, _, idx = a.partition(":")
            try:
                i = int(idx)
            except ValueError:
                i = -1
            if 0 <= i < len(songs):
                if op == "del":
                    songs.pop(i)
                    code = "removed"
                elif op == "up" and i > 0:
                    songs[i - 1], songs[i] = songs[i], songs[i - 1]
                elif op == "down" and i < len(songs) - 1:
                    songs[i + 1], songs[i] = songs[i], songs[i + 1]
        elif a == "clear":
            songs.clear()
            code = "cleared"
        elif a in ("add", "addlinks", "upload"):
            room = MAX_SONGS - len(songs)
            new = []
            if room <= 0:
                return "full", 0
            if a == "add":
                for vid in f.get("pick", [])[:room]:
                    if re.fullmatch(r"[A-Za-z0-9_-]{11}", vid):
                        new.append({"type": "yt", "src": vid, "title": one(f, "t_" + vid)[:150] or vid})
            elif a == "addlinks":
                new = songs_from_lines(one(f, "links"), room)
            else:
                up = f.get("fail", [None])[0]
                if not isinstance(up, tuple) or not up[1]:
                    return "none", 0
                fn, data = up
                ext = os.path.splitext(fn or "")[1].lower()
                if ext not in AUDIO:
                    return "badfile", 0
                name = secrets.token_hex(6) + ext
                with open(os.path.join(FILES, name), "wb") as w:
                    w.write(data)
                host = self.headers.get("Host") or ("127.0.0.1:%d" % PORT)
                new = [{"type": "url", "src": "%s://%s/f/%s" % ("https" if USE_TLS else "http", host, name),
                        "title": os.path.splitext(fn or "Lagu")[0][:80]}]
            have = {(s["type"], s["src"]) for s in songs}
            added = [s for s in new if (s["type"], s["src"]) not in have]
            if not songs and added:
                st["on"] = True  # lagu pertama: terus aktif
            songs.extend(added)
            code, n = ("added", len(added)) if added else ("none", 0)
        st["songs"] = songs[:MAX_SONGS]
        return code, n


class Server(ThreadingHTTPServer):
    daemon_threads = True

    def handle_error(self, request, client_address):
        pass


def main():
    global USE_TLS
    dload()
    threading.Thread(target=dev_flusher, daemon=True).start()
    httpd = Server(("0.0.0.0", PORT), H)
    # Guna cert Let's Encrypt (sah, dipercayai app) kalau ada. SENGAJA tak guna cert self-signed xray
    # (/etc/xray/xray.crt) — app Kancil ikut pengesahan TLS standard Android dan tak terima self-signed,
    # jadi HTTPS dengan cert tu gagal senyap dari app (panel ni macam "hilang", app fallback VPS lain).
    # Kata laluan admin tetap selamat walaupun http sebab /auth guna cabaran HMAC (kata laluan tak
    # pernah dihantar mentah) — cert LE ni untuk data lagu/nota disulitkan di talian sahaja.
    crt = key = None
    for fc in sorted(glob.glob("/etc/letsencrypt/live/*/fullchain.pem")):
        pk = os.path.join(os.path.dirname(fc), "privkey.pem")
        if os.path.exists(pk):
            crt, key = fc, pk
            break
    if crt and key:
        try:
            ctx = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
            ctx.load_cert_chain(crt, key)
            httpd.socket = ctx.wrap_socket(httpd.socket, server_side=True, do_handshake_on_connect=False)
            USE_TLS = True
        except Exception as ex:
            print("TLS (LE) tak boleh dipakai, guna http:", ex, flush=True)
    try:
        open(BASE + "/mode", "w").write("https" if USE_TLS else "http")
    except Exception:
        pass
    print("panel lagu v%d jalan, port %d %s" % (VER, PORT, "tls" if USE_TLS else "http"), flush=True)
    httpd.serve_forever()


if __name__ == "__main__":
    main()

PYEOF
chmod 700 "$D/server.py"
echo "$PORT" > "$D/port"
if [ ! -s "$D/pass" ]; then
  tr -dc 'A-Za-z0-9' </dev/urandom | head -c 14 > "$D/pass"
fi
chmod 600 "$D/pass"
cat > /etc/systemd/system/kancil-lagu.service <<EOF
[Unit]
Description=Panel lagu Kancil
After=network.target

[Service]
ExecStart=/usr/bin/python3 $D/server.py
Restart=always
RestartSec=3
User=root

[Install]
WantedBy=multi-user.target
EOF
systemctl daemon-reload
systemctl enable kancil-lagu >/dev/null 2>&1
systemctl restart kancil-lagu
if command -v ufw >/dev/null 2>&1 && ufw status 2>/dev/null | grep -q "Status: active"; then
  ufw allow "$PORT"/tcp >/dev/null 2>&1 || true
fi
if command -v iptables >/dev/null 2>&1; then
  iptables -C INPUT -p tcp --dport "$PORT" -j ACCEPT 2>/dev/null || iptables -I INPUT -p tcp --dport "$PORT" -j ACCEPT 2>/dev/null || true
fi
sleep 1.5
HOST=$(cat /etc/xray/domain 2>/dev/null || curl -s4 --max-time 5 ifconfig.me || echo IP-VPS)
if [ -f /etc/xray/xray.crt ] && [ -f /etc/xray/xray.key ]; then S=https; else S=http; fi
echo
if systemctl is-active --quiet kancil-lagu; then
  echo "=== PANEL LAGU SIAP ==="
else
  echo "=== GAGAL JALAN. Semak: journalctl -u kancil-lagu -n 20 ==="
fi
echo "Admin  : $S://$HOST:$PORT/admin"
echo "Pass   : $(cat $D/pass)"
echo "App baca: $S://$HOST:$PORT/lagu.json"
echo
echo "Buka port $PORT (TCP) di firewall cloud VPS (Tencent: Security Group)."
