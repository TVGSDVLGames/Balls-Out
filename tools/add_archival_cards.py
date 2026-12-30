from pathlib import Path
import hashlib, io, json, urllib.parse, urllib.request, urllib.error, time
from PIL import Image, ImageDraw, ImageFont, ImageOps
root=Path("recovered")
assets=root/"assets"
records=json.loads((root/"cards.json").read_text())
items=[
("029","Al Capone","1931","Chicago, IL","Tax evasion conviction","Capone was convicted of federal income tax evasion in 1931.","https://www.fbi.gov/history/cases-and-criminals/al-capone","Al Capone in 1929.jpg",False),
("030","John Dillinger","1934","Midwestern US","Federal investigation","Dillinger became the subject of a federal investigation during the 1930s bank robbery cases.","https://www.fbi.gov/history/cases-and-criminals/john-dillinger","John Dillinger mug shot.jpg",False),
("031","Alvin Karpis","1958","Alcatraz, CA","Prison record","This 1958 photograph documents Karpis during his imprisonment at Alcatraz.","https://www.fbi.gov/history/cases-and-criminals/barker-karpis-gang","Alvin Karpis Alcatraz 1958.jpg",True),
("032","George Kelly","1933","United States","Kidnapping case","Kelly was implicated in the 1933 kidnapping of an oil executive and arrested that year.","https://www.fbi.gov/history/cases-and-criminals/machine-gun-kelly","George “Machine Gun” Kelly.jpg",False),
("033","Charles Ponzi","1920","Boston, MA","Mail fraud conviction","Ponzi pleaded guilty to federal mail fraud in 1920 and was sentenced to five years in prison.","https://postalmuseum.si.edu/exhibition/behind-the-badge-case-histories-scams-and-schemes/ponzi-scheme","Charles Ponzi.jpg",True),
("034","Parker & Barrow","1934","United States","Identification record","Federal investigators issued this identification order concerning Bonnie Parker and Clyde Barrow in May 1934.","https://www.fbi.gov/history/cases-and-criminals/bonnie-and-clyde/bonnie-and-clyde","Bonnie and Clyde DOJ ID Order No. 1227.jpg",True),
("035","John Gotti","1992","New York","Racketeering conviction","Gotti was convicted of murder and racketeering in April 1992 after a joint federal and local investigation.","https://www.fbi.gov/history/cases-and-criminals/john-gotti","JohnGottiFBIFullMugshot.jpg",False),
("036","Willie Sutton","1952","New York","Arrest record","Sutton, an early addition to the FBI's wanted list, was arrested in New York in 1952.","https://www.fbi.gov/history/cases-and-criminals/willie-sutton","Willie Sutton.jpg",False),
("037","Clyde Barrow","1933","United States","Federal identification order","The Division of Investigation issued identification order 1211 in October 1933.","https://www.fbi.gov/history/cases-and-criminals/bonnie-and-clyde/bonnie-and-clyde","Clyde Barrow DOJ ID Order No. 1211.jpg",True),
]
font="/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf"
regular="/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf"
frame=Image.open(assets/"021.png").convert("RGBA")
assert frame.size==(640,860),frame.size
def fit(draw,text,maxw,start,fontfile=font):
    for n in range(start,11,-1):
        f=ImageFont.truetype(fontfile,n)
        if draw.textlength(text,font=f)<=maxw:return f
    raise RuntimeError(text)
def download(filename):
    normalized=filename.replace(" ","_")
    digest=hashlib.md5(normalized.encode()).hexdigest()
    quoted=urllib.parse.quote(normalized)
    url="https://upload.wikimedia.org/wikipedia/commons/"+digest[0]+"/"+digest[:2]+"/"+quoted if filename in {"Alvin Karpis Alcatraz 1958.jpg","Charles Ponzi.jpg","Bonnie and Clyde DOJ ID Order No. 1227.jpg","JohnGottiFBIFullMugshot.jpg","Willie Sutton.jpg","Clyde Barrow DOJ ID Order No. 1211.jpg"} else "https://upload.wikimedia.org/wikipedia/commons/thumb/"+digest[0]+"/"+digest[:2]+"/"+quoted+"/960px-"+quoted
    if filename=="Bonnie and Clyde DOJ ID Order No. 1227.jpg":
        url="https://www.fbi.gov/image-repository/history/bonnie-clyde-io.jpeg/@@images/image"
    error=None
    for attempt in range(2):
        try:
            req=urllib.request.Request(url,headers={"User-Agent":"CaseArchiveEducationalGame/1.0 (archival image attribution; public domain)"})
            with urllib.request.urlopen(req,timeout=35) as res: data=res.read()
            photo=Image.open(io.BytesIO(data)).convert("RGB")
            photo.load()
            assert min(photo.size)>150
            return photo
        except urllib.error.HTTPError as e:
            error=e
            if e.code in (403,404,429): break
            time.sleep(3)
        except Exception as e:
            error=e
            time.sleep(3)
    raise RuntimeError(f"{filename}: {error}")
existing={r["id"] for r in records}
for id,name,year,loc,tag,desc,source,filename,document in items:
    if id in existing and (assets/f"{id}.png").exists(): continue
    try:
        photo=download(filename)
    except Exception as e:
        print(f"SKIP {id}: {e}",flush=True)
        continue
    print(id,filename,photo.size,flush=True)
    time.sleep(2)
    photo=ImageOps.grayscale(photo)
    photo=ImageOps.autocontrast(photo,cutoff=1).convert("RGB")
    card=frame.copy()
    d=ImageDraw.Draw(card)
    d.rectangle((57,36,583,787),fill="#10141c")
    if document:
        # Preserve the full source document rather than cropping away its context.
        scaled=ImageOps.contain(photo,(527,476),Image.Resampling.LANCZOS)
        card.paste(scaled,(57+(527-scaled.width)//2,76+(476-scaled.height)//2))
    else:
        card.paste(ImageOps.fit(photo,(527,476),Image.Resampling.LANCZOS,centering=(0.5,0.36)),(57,76))
    d=ImageDraw.Draw(card)
    d.rectangle((57,552,583,557),fill="#b9c2cb")
    title=f"CASE ARCHIVE  /  {'EVIDENCE' if document else 'PERSON'} RECORD  {id}"
    d.text((72,43),title,font=fit(d,title,495,22),fill="#d6dae2")
    d.text((73,573),name.upper(),font=fit(d,name.upper(),495,46),fill="#f3f1ee")
    d.text((74,639),f"{year}  /  {loc.upper()}",font=fit(d,f"{year}  /  {loc.upper()}",495,25),fill="#c6d1df")
    d.text((74,687),tag.upper(),font=fit(d,tag.upper(),495,24),fill="#e8af6a")
    d.text((74,745),"AUTHENTIC ARCHIVE  •  PUBLIC DOMAIN",font=fit(d,"AUTHENTIC ARCHIVE  •  PUBLIC DOMAIN",495,18,regular),fill="#acb2bc")
    card.save(assets/f"{id}.png",optimize=True)
    if id not in existing:
        records.append(dict(id=id,case=name,year=year,loc=loc,name=tag,rarity=0,description=desc,url=source,kind="Evidence record" if document else "Person record",photo_source="https://commons.wikimedia.org/wiki/File:"+urllib.parse.quote(filename.replace(" ","_")),photo_license="Public domain in the United States"))
(root/"cards.json").write_text(json.dumps(records,ensure_ascii=False,indent=2)+"\n")
assert len(records)>=30 and len({r["id"] for r in records})==len(records)
print(f"Verified collection size: {len(records)}",flush=True)
