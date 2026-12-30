import functools, http.server, sys, threading, pathlib, json, time
from playwright.sync_api import sync_playwright
out=pathlib.Path("browser-qa")
out.mkdir(exist_ok=True)
class Handler(http.server.SimpleHTTPRequestHandler):
    def end_headers(self):
        self.send_header("Cross-Origin-Opener-Policy","same-origin")
        self.send_header("Cross-Origin-Embedder-Policy","require-corp")
        self.send_header("Cross-Origin-Resource-Policy","same-origin")
        super().end_headers()
server=http.server.ThreadingHTTPServer(("127.0.0.1",0),functools.partial(Handler,directory=sys.argv[1]))
threading.Thread(target=server.serve_forever,daemon=True).start()
url=f"http://127.0.0.1:{server.server_port}/index.html"
report=[]
with sync_playwright() as p:
    browser=p.chromium.launch(args=["--use-angle=swiftshader","--enable-unsafe-swiftshader","--autoplay-policy=no-user-gesture-required"])
    for name,w,h,mobile in [("desktop",1280,720,False),("portrait",390,844,True)]:
        context=browser.new_context(viewport={"width":w,"height":h},has_touch=mobile,is_mobile=mobile,device_scale_factor=1)
        page=context.new_page()
        messages=[]
        page.on("console",lambda m: messages.append({"type":m.type,"text":m.text}))
        page.on("pageerror",lambda e: messages.append({"type":"pageerror","text":str(e)}))
        page.goto(url,wait_until="domcontentloaded",timeout=60000)
        page.wait_for_function("crossOriginIsolated === true")
        page.wait_for_function("""() => {const c=document.querySelector('canvas'); const s=document.querySelector('#status');return c && c.width>100 && c.height>100 && (!s || getComputedStyle(s).display==='none')}""",timeout=90000)
        page.wait_for_timeout(2500)
        page.screenshot(path=str(out/f"{name}-shop.png"))
        # Native primary action is centered, 79 logical pixels above the bottom.
        canvas=page.locator("canvas").bounding_box()
        if not canvas: raise RuntimeError("Game canvas missing")
        scale=canvas["width"]/(640 if mobile else 1280)
        x=canvas["x"]+canvas["width"]/2
        y=canvas["y"]+canvas["height"]-79*scale
        page.mouse.click(x,y)
        page.wait_for_timeout(5000)
        page.screenshot(path=str(out/f"{name}-pack.png"))
        # Complete the pack using Reveal All centered at the bottom.
        page.mouse.click(x,canvas["y"]+canvas["height"]-30*scale)
        page.wait_for_timeout(1200)
        page.screenshot(path=str(out/f"{name}-results.png"))
        page.reload(wait_until="domcontentloaded")
        page.wait_for_function("""() => {const c=document.querySelector('canvas');const s=document.querySelector('#status');return c&&c.width>100&&(!s||getComputedStyle(s).display==='none')}""",timeout=90000)
        page.wait_for_timeout(1500)
        page.screenshot(path=str(out/f"{name}-reload.png"))
        report.append({"viewport":name,"canvas":canvas,"messages":messages})
        errors=[m for m in messages if m["type"]=="pageerror" or "SCRIPT ERROR" in m["text"] or "Parse Error" in m["text"]]
        if errors: raise RuntimeError(str(errors))
        context.close()
    browser.close()
(out/"report.json").write_text(json.dumps(report,indent=2))
server.shutdown()
print("PASS: browser launches, pack interaction, and reload at desktop and portrait viewports")
