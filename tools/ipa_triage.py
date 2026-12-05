#!/usr/bin/env python3
"""Read-only IPA/ZIP triage. No extraction, installation, or app execution.
Usage: python3 tools/ipa_triage.py /path/to/VK.-2.2-unsigned.zip [--out ./ipa-report]
Python 3.9+, standard library only.
"""
import argparse, hashlib, json, plistlib, re, sys, zipfile
from collections import Counter
from pathlib import Path

GROUPS = {
 "region": ["region","carrier_region","sys_region","store_region","simcountry","sim_country","countryiso","mcc","mnc","telephony","locale","timezone","geoip","country_code"],
 "tiktok": ["musically","tiktok","aweme","douyin","bytedance","feed","recommend","player","video"],
 "features": ["no_ads","ads","download","watermark","autoplay","auto_play","hide_ui","save_video","copy_link","verified","anonymous","settings"],
 "hooks": ["substrate","substitute","libhooker","ellekit","fishhook","dylib","tweak","logos","hookfunction","interpose"],
}
MAGICS = {b"\xfe\xed\xfa\xce",b"\xce\xfa\xed\xfe",b"\xfe\xed\xfa\xcf",b"\xcf\xfa\xed\xfe",b"\xca\xfe\xba\xbe",b"\xbe\xba\xfe\xca"}

def sha256(path):
 h=hashlib.sha256()
 with path.open("rb") as f:
  for b in iter(lambda:f.read(4*1024*1024),b""): h.update(b)
 return h.hexdigest()

def plist(zf,name):
 try:
  with zf.open(name) as f: return plistlib.load(f)
 except Exception: return None

def main():
 p=argparse.ArgumentParser()
 p.add_argument("archive",type=Path)
 p.add_argument("--out",type=Path,default=Path("ipa-triage-report"))
 p.add_argument("--max-binary-mb",type=int,default=1024)
 a=p.parse_args()
 src=a.archive.expanduser().resolve()
 if not src.is_file(): p.error("Archive not found: "+str(src))
 a.out.mkdir(parents=True,exist_ok=True)
 report={"archive":src.name,"size_bytes":src.stat().st_size,"sha256":sha256(src),"zip_entries":0,
 "read_only":True,"executed_app_code":False,"extracted_files":False,"bundles":[],"frameworks":[],
 "dylibs":[],"appex":[],"profiles":[],"code_resources":[],"privacy_manifests":[],"macho_candidates":[],
 "keyword_hits":{},"notes":["Static triage only. Keyword matches are leads, not proof a feature works.",
 "Missing strings do not prove a feature is absent; symbols may be stripped or strings encrypted.",
 "This report does not validate signatures or establish that the app is safe or installable."]}
 totals={k:Counter() for k in GROUPS}
 max_bytes=a.max_binary_mb*1024*1024
 with zipfile.ZipFile(src) as z:
  infos=z.infolist(); report["zip_entries"]=len(infos)
  report["top_level"]=sorted({x.filename.split("/",1)[0] for x in infos if x.filename})
  for info in infos:
   n=info.filename; low=n.lower(); base=n.rsplit("/",1)[-1]
   if base=="Info.plist":
    obj=plist(z,n)
    if isinstance(obj,dict):
     keys=["CFBundleIdentifier","CFBundleName","CFBundleDisplayName","CFBundleShortVersionString","CFBundleVersion","MinimumOSVersion","DTPlatformVersion","NSExtension"]
     meta={k:obj[k] for k in keys if k in obj}
     if meta: report["bundles"].append({"path":n,"metadata":meta})
   if ".framework/" in low or low.endswith(".framework"): report["frameworks"].append(n)
   if low.endswith(".dylib"): report["dylibs"].append(n)
   if ".appex/" in low: report["appex"].append(n)
   if low.endswith("embedded.mobileprovision"): report["profiles"].append(n)
   if low.endswith("_codesignature/coderesources"): report["code_resources"].append(n)
   if base=="PrivacyInfo.xcprivacy": report["privacy_manifests"].append(n)
  for info in infos:
   n=info.filename; low=n.lower()
   if info.is_dir() or info.file_size<256*1024: continue
   if low.endswith((".png",".jpg",".jpeg",".webp",".mp4",".mov",".car",".db",".sqlite",".ttf",".otf")): continue
   found={k:set() for k in GROUPS}
   try:
    with z.open(n) as f:
     head=f.read(8); is_macho=head[:4] in MAGICS; total=len(head); tail=head.lower()
     while total<max_bytes:
      chunk=f.read(min(1024*1024,max_bytes-total))
      if not chunk: break
      data=tail+chunk; lowdata=data.lower()
      for group,words in GROUPS.items():
       for word in words:
        if word.encode("ascii") in lowdata: found[group].add(word)
      total+=len(chunk); tail=data[-128:]
    if is_macho: report["macho_candidates"].append(n)
    compact={k:sorted(v) for k,v in found.items() if v}
    if compact:
     report["keyword_hits"][n]=compact
     for group,words in compact.items():
      for word in words: totals[group][word]+=1
   except Exception as e:
    report["keyword_hits"][n]={"scan_error":[str(e)]}
 report["frameworks"]=sorted(set(report["frameworks"]))
 report["dylibs"]=sorted(set(report["dylibs"]))
 report["appex"]=sorted(set(report["appex"]))
 report["profiles"]=sorted(set(report["profiles"]))
 report["code_resources"]=sorted(set(report["code_resources"]))
 report["privacy_manifests"]=sorted(set(report["privacy_manifests"]))
 report["macho_candidates"]=sorted(set(report["macho_candidates"]))
 report["keyword_hit_summary"]={k:dict(v) for k,v in totals.items()}
 jp=a.out/"ipa-triage.json"; mp=a.out/"ipa-triage.md"
 jp.write_text(json.dumps(report,ensure_ascii=False,indent=2),encoding="utf-8")
 lines=["# IPA static triage","",f"- Archive: {report['archive']}",f"- Size: {report['size_bytes']} bytes",f"- SHA-256: {report['sha256']}",f"- ZIP entries: {report['zip_entries']}","- Read-only: yes; app code executed: no; files extracted: no","","## Bundle metadata"]
 for x in report["bundles"]: lines.append("- "+x["path"]+": "+json.dumps(x["metadata"],ensure_ascii=False))
 for title,key in [("Frameworks","frameworks"),("Dynamic libraries","dylibs"),("App extensions","appex"),("Provisioning profiles","profiles"),("Code signature resources","code_resources"),("Privacy manifests","privacy_manifests"),("Mach-O candidates","macho_candidates")]:
  lines.extend(["","## "+title])
  lines.extend(["- "+str(v) for v in report[key]] or ["- None detected"])
 lines.extend(["","## Keyword summary"])
 for group,items in report["keyword_hit_summary"].items():
  lines.append("- **"+group+"**: "+(", ".join(k+" ("+str(v)+")" for k,v in items.items()) if items else "no matches"))
 lines.extend(["","## Limitations"]+["- "+x for x in report["notes"]]+[""])
 mp.write_text("\n".join(lines),encoding="utf-8")
 print("Report:",mp); print("JSON:",jp); print("SHA-256:",report["sha256"])

if __name__=="__main__":
 try: main()
 except (zipfile.BadZipFile,OSError) as e:
  print("Archive error:",e,file=sys.stderr); sys.exit(2)
