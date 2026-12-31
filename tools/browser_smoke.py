import functools, http.server, sys, threading, pathlib, json
from playwright.sync_api import sync_playwright
out=pathlib.Path("browser-qa")
out.mkdir(exist_ok=True)
# Exercise the actual production launcher/service worker without artificial isolation headers.
server=http.server.ThreadingHTTPServer(("127.0.0.1",0),functools.partial(http.server.SimpleHTTPRequestHandler,directory=sys.argv[1]))
threading.Thread(target=server.serve_forever,daemon=True).start()
url=f"http://127.0.0.1:{server.server_port}/index.html"
report=[]
def snapshot(page):
    return page.evaluate("window.__caseArchiveQA")
def wait(page,condition):
    page.wait_for_function("() => {const q=window.__caseArchiveQA; return !!q && ("+condition+")}",timeout=45000)
    return snapshot(page)
def click(page,key):
    q=snapshot(page)
    target=q["targets"][key]
    c=page.locator("canvas").bounding_box()
    assert c and q["width"]>0 and q["height"]>0
    page.mouse.click(c["x"]+target["x"]*c["width"]/q["width"],c["y"]+target["y"]*c["height"]/q["height"])
def run(browser,name,w,h,mobile):
    context=browser.new_context(viewport={"width":w,"height":h},has_touch=mobile,is_mobile=mobile,device_scale_factor=1)
    page=context.new_page()
    messages=[]
    def console(m):
        messages.append({"type":m.type,"text":m.text})
        if "CASE_ARCHIVE_QA " in m.text:
            try:
                q=json.loads(m.text.split("CASE_ARCHIVE_QA ",1)[1])
                page.evaluate("(q)=>window.__caseArchiveQA=q",q)
            except Exception as e:
                print("QA console bridge:",str(e),flush=True)
        elif m.type=="error":
            print("BROWSER ERROR:",m.text,flush=True)
    page.on("console",console)
    page.on("pageerror",lambda e: messages.append({"type":"pageerror","text":str(e)}))
    try:
        page.goto(url,wait_until="domcontentloaded",timeout=60000)
        initial=wait(page,"q.version === '2.0 P01' && q.state === 'shop' && q.credits === 1500")
        assert initial["portrait"]==mobile,(name,initial)
        assert page.evaluate("crossOriginIsolated"),"Production isolation failed"
        page.screenshot(path=str(out/f"{name}-shop.png"))
        click(page,"primary")
        pack=wait(page,"q.state === 'reveal' && q.pending === 5 && q.credits === 1250 && q.packs === 1")
        page.screenshot(path=str(out/f"{name}-pack.png"))
        click(page,"primary")
        wait(page,"q.state === 'reveal' && q.revealed === 1 && q.owned === 1 && q.shown_face")
        page.screenshot(path=str(out/f"{name}-reveal.png"))
        click(page,"primary")
        wait(page,"q.state === 'reveal' && !q.shown_face && q.revealed === 1")
        click(page,"RevealAll")
        result=wait(page,"q.state === 'results' && q.revealed === 5 && q.owned === 5 && q.credits === 1250")
        page.wait_for_timeout(600)
        page.screenshot(path=str(out/f"{name}-results.png"))
        page.reload(wait_until="domcontentloaded")
        restored=wait(page,"q.state === 'results' && q.pending === 5 && q.revealed === 5 && q.owned === 5 && q.credits === 1250")
        click(page,"primary")
        wait(page,"q.state === 'shop' && q.pending === 0 && q.owned === 5 && q.credits === 1250")
        page.reload(wait_until="domcontentloaded")
        wait(page,"q.state === 'shop' && q.pending === 0 && q.owned === 5 && q.credits === 1250")
        errors=[m for m in messages if m["type"]=="pageerror" or "SCRIPT ERROR" in m["text"] or "Parse Error" in m["text"]]
        if errors: raise RuntimeError(str(errors))
        report.append({"viewport":name,"status":"passed","initial":initial,"result":result,"restored":restored,"messages":messages})
        print("PASS:",name,"production launcher, purchase, individual reveal, reveal all, results, two reloads",flush=True)
    except Exception:
        page.screenshot(path=str(out/f"{name}-failure.png"))
        print("FAILURE STATE:",name,page.url,snapshot(page),json.dumps(messages[-30:]),flush=True)
        raise
    finally:
        context.close()
with sync_playwright() as p:
    browser=p.chromium.launch(args=["--use-angle=swiftshader","--enable-unsafe-swiftshader","--autoplay-policy=no-user-gesture-required"])
    for name,w,h,mobile in [("desktop",1280,720,False),("portrait",390,844,True)]:
        run(browser,name,w,h,mobile)
    browser.close()
    # Linux WebKit is a useful engine check, not a substitute for actual iOS Safari.
    try:
        webkit=p.webkit.launch()
        run(webkit,"webkit-portrait",390,844,True)
        webkit.close()
    except Exception as e:
        report.append({"viewport":"webkit-portrait","status":"not verified","reason":str(e)})
        print("WEBKIT NOT VERIFIED:",str(e),flush=True)
(out/"report.json").write_text(json.dumps(report,indent=2))
server.shutdown()
print("PASS: Chromium production browser state assertions",flush=True)
