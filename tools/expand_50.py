from pathlib import Path
from PIL import Image, ImageDraw, ImageFont, ImageOps
import io,json,urllib.request,urllib.error,time,hashlib
root=Path("recovered")
assets=root/"assets"
records=json.loads((root/"cards.json").read_text())
base="https://www.fbi.gov/image-repository/history/"
# The filenames and historical claims are from the FBI's own historical photo catalog.
# Reserve entries are used only if a primary image is unavailable.
candidates=[
("First ID Order","1919","Virginia","Identification order","The Bureau issued its first identification order for William N. Bishop, a soldier who had left military custody.","first-io-2.jpeg",True),
("Will West","1903","Leavenworth, KS","Identification history","A mistaken identification at Leavenworth helped demonstrate why fingerprint records were more reliable than body measurements.","will-west.jpeg",True),
("Charles Appel","1930s","Washington, DC","Forensic laboratory","Appel founded the Bureau's Technical Laboratory, which developed scientific evidence examination.","charles_appel.jpg",False),
("Fingerprint Division","1929","United States","Historical photograph","Fingerprint examiners worked in the Identification Division after the Bureau began managing national fingerprint records in 1924.","ident-1929.jpeg",True),
("Alger Hiss","1950","United States","Perjury conviction","Hiss was convicted of perjury on January 21, 1950.","alger-hiss.jpeg",False),
("Elizabeth Bentley","1945","United States","FBI case file","Bentley defected from Soviet intelligence in 1945 and provided information about alleged espionage.","bentley-fbi-file.jpeg",True),
("Dickinson Doll Shop","1940s","New York, NY","Espionage investigation","Velvalee Dickinson's New York doll shop was associated with an FBI investigation into wartime espionage.","velvalee-dickinson-shop.jpeg",True),
("Alcatraz Island","2008","San Francisco, CA","Historical site","This aerial photograph records the island that housed the federal prison associated with the unresolved 1962 escape.","alcatraz.jpeg",True),
("Alcatraz Evidence","1962","San Francisco, CA","Recovered evidence","The FBI archive preserves this photograph of an object recovered during the investigation into the 1962 disappearance of three prisoners.","alcatraz-head-2.jpg",True),
("Watergate Complex","1972","Washington, DC","Burglary investigation","The 1972 burglary at Democratic National Committee headquarters led to investigations and President Nixon's resignation.","watergate-complex-2.jpg",True),
("Mark Felt","1970s","Washington, DC","Watergate source","Former FBI deputy director Mark Felt later identified himself as the confidential source known as Deep Throat.","mark-felt.jpeg",False),
("Founding Order","1908","Washington, DC","Federal document","Attorney General Charles J. Bonaparte signed the July 1908 order establishing the force of special agents that became the FBI.","original-order.jpeg",True),
("Forensic Laboratory","1950s","United States","Scientific examination","A historical photograph documents a laboratory technician working during the expansion of scientific criminal investigation.","lab-technician.jpeg",True),
("Fingerprint Archives","1940s","Washington, DC","Identification division","During World War II, fingerprint records and examiners occupied space in a National Guard armory.","fingerprint-work-armory.jpeg",True),
("Wartime Laboratory","1940s","United States","Evidence analysis","The FBI laboratory used scientific equipment to examine evidence during World War II.","lab-1940s.jpeg",True),
("Evidence Examination","1961","United States","Laboratory photograph","A historical FBI photograph shows a laboratory agent examining physical evidence.","lab-evidence.jpeg",True),
]
font="/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf"
regular="/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf"
frame=Image.open(assets/"021.png").convert("RGBA")
assert frame.size==(640,860)
def fit(d,t,limit,start,path=font):
    for n in range(start,11,-1):
        f=ImageFont.truetype(path,n)
        if d.textlength(t,font=f)<=limit:return f
    raise ValueError(t)
def get_image(file):
    url=base+file+"/@@images/image"
    req=urllib.request.Request(url,headers={"User-Agent":"CaseArchiveEducationalGame/1.0 (historical source attribution)"})
    with urllib.request.urlopen(req,timeout=20) as r:
        data=r.read(12_000_000)
        if r.headers.get_content_type() not in ("image/jpeg","image/png","image/webp","image/gif","application/octet-stream"):raise ValueError("not an image")
    im=Image.open(io.BytesIO(data)).convert("RGB")
    im.load()
    if min(im.size)<100:raise ValueError("image too small")
    return im,hashlib.sha256(data).hexdigest()
def render_card(id,name,year,loc,tag,im,doc):
    card=frame.copy()
    d=ImageDraw.Draw(card)
    d.rectangle((57,36,583,787),fill="#10141c")
    # Preserve original photo colors and complete documents; no synthetic imagery.
    if doc:
        photo=ImageOps.contain(im,(527,476),Image.Resampling.LANCZOS)
        card.paste(photo,(57+(527-photo.width)//2,76+(476-photo.height)//2))
    else:
        card.paste(ImageOps.fit(im,(527,476),Image.Resampling.LANCZOS,centering=(0.5,0.37)),(57,76))
    d=ImageDraw.Draw(card)
    d.rectangle((57,552,583,557),fill="#b9c2cb")
    title=f"CASE ARCHIVE  /  {'EVIDENCE' if doc else 'PERSON'} RECORD  {id}"
    d.text((72,43),title,font=fit(d,title,495,22),fill="#d6dae2")
    d.text((73,573),name.upper(),font=fit(d,name.upper(),495,46),fill="#f3f1ee")
    d.text((74,639),f"{year}  /  {loc.upper()}",font=fit(d,f"{year}  /  {loc.upper()}",495,25),fill="#c6d1df")
    d.text((74,687),tag.upper(),font=fit(d,tag.upper(),495,24),fill="#e8af6a")
    d.text((74,745),"HISTORICAL IMAGE  •  FBI ARCHIVE",font=fit(d,"HISTORICAL IMAGE  •  FBI ARCHIVE",495,18,regular),fill="#acb2bc")
    return card
existing={r["case"] for r in records}
for name,year,loc,tag,desc,file,doc in candidates:
    if len(records)>=50:break
    if name in existing:continue
    try:
        im,digest=get_image(file)
    except Exception as e:
        print(f"SKIP {name}: {e}",flush=True)
        continue
    id=f"{max(int(r['id']) for r in records)+1:03}"
    photo_page=base+file+"/view"
    render_card(id,name,year,loc,tag,im,doc).save(assets/f"{id}.png",optimize=True)
    records.append(dict(id=id,case=name,year=year,loc=loc,name=tag,rarity=0,description=desc,url=photo_page,kind="Evidence record" if doc else "Person record",photo_source=photo_page,photo_credit="FBI historical image repository",photo_sha256=digest,artwork_type="Historical photograph or document"))
    print(id,name,im.size,flush=True)
    time.sleep(0.65)
# Correct existing metadata without breaking save IDs.
for r in records:
    if r["id"]=="034":
        r["photo_source"]="https://www.fbi.gov/image-repository/history/bonnie-clyde-io.jpeg/view"
        r["photo_credit"]="FBI historical image repository"
    if not r.get("photo_source"):
        r["artwork_type"]="Illustrated record; original image provenance not verified"
    else:
        r.setdefault("artwork_type","Historical photograph or document")
    assert (assets/f"{r['id']}.png").is_file(),r["id"]
    assert r.get("url","").startswith("https://"),r["id"]
(root/"cards.json").write_text(json.dumps(records,ensure_ascii=False,indent=2)+"\n")
assert len(records)<=50 and len({r["id"] for r in records})==len(records)
print(f"Verified collection size: {len(records)}",flush=True)
