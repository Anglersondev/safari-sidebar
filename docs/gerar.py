#!/usr/bin/env python3
"""Gera as páginas de docs/ (GitHub Pages), o llms.txt, o sitemap e o FAQ do README. Uso: python3 docs/gerar.py"""
import datetime, html, json, os, re

AQUI = os.path.dirname(os.path.abspath(__file__))
RAIZ = os.path.dirname(AQUI)
SITE = "https://anglersondev.github.io/safari-sidebar/"
REPO = "https://github.com/Anglersondev/safari-sidebar"
BAIXAR = REPO + "/releases/latest"
VERSAO = re.search(r"CFBundleShortVersionString</key><string>([^<]+)", open(os.path.join(RAIZ, "Resources/Info.plist"), encoding="utf-8").read())[1]
HOJE = datetime.date.today().isoformat()

RESUMO = ("Safari Sidebar is a free, lightweight Mac app that adds a sidebar next to Safari with vertical tabs, folders, "
          "favorites, spaces, themes and tab suspension that you can set for each space and folder. It is a native Swift app, runs on macOS 14 or later on Apple silicon "
          "and Intel Macs, and is available in 35 languages.")
FAQ = [
    ("What is Safari Sidebar?", RESUMO),
    ("Does Safari have vertical tabs on Mac?", "Yes. Apple added built-in vertical tabs with macOS 27.3. Safari Sidebar is a separate app for people who also want folders with colors and icons, spaces, saved tabs, themes and tab suspension in the same column. It is built for macOS 14 or later."),
    ("How do I get Arc-style spaces in Safari?", "Install Safari Sidebar and create a space for each part of your life, such as Work and Personal. Each space keeps its own tabs, color, icon and, if you like, its own theme, and you switch with Control and a number from 1 to 9. You keep using Safari, with your passwords and extensions."),
    ("Is Safari Sidebar a Safari extension?", "No. It is a separate Mac app that works alongside Safari, so there is nothing to turn on in Safari's extension settings."),
    ("How do I close duplicate tabs in Safari?", "Open the sidebar. When the same page is open more than once, Safari Sidebar shows how many copies there are, and Close copies closes them. The tab you are using stays open, and the closed ones can be reopened from the clock next to New tab."),
    ("How do I reopen a closed tab in Safari?", "In Safari Sidebar, press Option, Shift, Command and T, or click the clock next to New tab to see the last tabs you closed and pick one."),
    ("Can I move my bookmarks from Chrome or Arc to Safari Sidebar?", "Yes. Go to Settings, then General, and choose to bring favorites from Chrome or Arc. Folders come along, Arc spaces become spaces, and sites you already saved are not added again. Nothing changes in the other browser."),
    ("Can it reduce Safari memory usage?", "Yes, mostly by suspending tabs. Suspending closes a tab in the browser and keeps it in the sidebar, so its memory is freed, and one click opens it again. Automatic suspension is off until you turn it on, for everything or only for the spaces and folders you choose. Lightening tabs without closing them saves much less."),
    ("Can I set a different suspend time for each space or folder?", "Yes. Right-click a space or a folder, choose Suspend after and pick a time or Never. A space time applies to the sites saved directly in it, and a folder time applies to the sites in that folder. Anything you do not set follows your general setting. Tabs playing sound, in a call or with unsent text are left alone."),
    ("Can I use only my Safari bookmarks in the sidebar?", "Yes. Connect your Safari favorites, then in Settings choose to show only the favorites. You can also display them like a space, with a large colored title for each folder. The app only reads your Safari bookmarks and never changes them."),
    ("Can I change how the sidebar looks?", "Yes. There are 24 ready-made themes, including gradient ones, and you can save your own look as a theme. Four list styles change icon backgrounds, folder lines, titles and how the current tab is marked, and each of these can also be set on its own."),
    ("Will I lose my saved sites?", "The app keeps a backup of your library every day and another before anything is deleted: the last 10, plus weekly and monthly copies. With iCloud sync on, backups are also stored in your iCloud Drive. Deleted sites stay in the app's trash for 30 days. No backup is a full guarantee, so export your library now and then."),
    ("Which browsers does it support?", "Safari is the main focus. The sidebar can also list tabs from Safari Technology Preview, Google Chrome, Brave, Microsoft Edge, Vivaldi and Arc."),
    ("Is it free?", "Yes, it is free to download from GitHub. Donations are optional and help keep the project active."),
    ("Is it private?", "The app has no analytics, tracking or account. Your library stays on your Mac, and in your own iCloud Drive if you turn on sync. It contacts the sites you save to load their icons, search suggestions send what you type to your chosen search engine unless you turn them off, and once a day it asks GitHub if there is a new version, which you can also turn off."),
    ("Does Safari Sidebar have bugs?", "You may run into some. If you do, open an issue on GitHub and say what happened, which macOS version you use and how to repeat it."),
    ("Can I contribute to the code?", "Yes. Experienced Swift and macOS developers are welcome to fix bugs, test on different Macs, review code and improve translations. The contributing guide on GitHub explains how to start."),
    ("Why does macOS show a warning when I open it?", "The app is not notarized by Apple yet. If macOS blocks it, open System Settings, choose Privacy & Security and click Open Anyway."),
]
RECURSOS = [
    ("Vertical tabs", "See, switch and close your open Safari tabs from one column."),
    ("Folders and favorites", "Keep sites as icons or a list, in folders with their own color and icon. Your existing Safari bookmarks can show up too."),
    ("Spaces", "Separate work from personal life. Each space has its own tabs, color and icon."),
    ("Saved tabs", "A saved site stays in the sidebar after you close it in the browser. One click brings it back."),
    ("Tab clean-up", "Close duplicate tabs in one click, reopen closed tabs, or pick several to save, move or close together."),
    ("Tab suspension", "Free memory by suspending tabs you are not using, with a different time for each space and folder if you like. Tabs playing sound or in a call are left alone."),
    ("Quick search", "Find tabs, saved sites and web results from one bar, with suggestions."),
    ("Folders and icons", "Open folders downwards or to the side. Show a symbol on the folder or alone as a thin line icon, in any color."),
    ("Easy settings", "Layouts shown as drawings, a live preview, a search box and a button to reset everything without losing sites."),
    ("Themes", "24 ready-made themes with solid and gradient backgrounds, your own saved themes, any color, fonts and text size, all with a live preview. Give each space its own theme, or switch between day and night."),
    ("Favorites like a space", "Show your Safari folders as large sections with their own color and icon, next to your space or on their own."),
    ("List styles", "Classic, Clean, Colorful or Projects, or choose icon backgrounds, folder lines, titles, selection, corners and favorites per row."),
    ("Import from Chrome and Arc", "Bring your bookmarks, folders and Arc spaces with one click, without duplicates."),
    ("Your own shortcuts", "Change the main keyboard shortcuts to the keys you prefer."),
    ("iCloud sync and backups", "Optional sync between your Macs. A backup every day and before anything is deleted, with weekly and monthly copies."),
]
CSS = """:root{color-scheme:light dark;--f:#fff;--t:#16181d;--m:#565d6b;--l:#dfe3ea;--p:#f5f6f9;--a:#6a3fa0;--b:#6a3fa0}
@media(prefers-color-scheme:dark){:root{--f:#15161a;--t:#f1f2f5;--m:#a9afbc;--l:#2d3038;--p:#1d1f25;--a:#c9a8f5}}
*{box-sizing:border-box}body{margin:0;background:var(--f);color:var(--t);font:17px/1.6 -apple-system,BlinkMacSystemFont,"Segoe UI",sans-serif}
main,header,footer{max-width:1000px;margin:auto;padding:0 20px}header{display:flex;flex-wrap:wrap;gap:4px 22px;align-items:center;padding-block:14px}
header a{color:var(--t);text-decoration:none;padding:8px 0}header a:first-child{font-weight:650;margin-right:auto;display:flex;gap:10px;align-items:center}
h1{font-size:clamp(2rem,5.5vw,3.2rem);line-height:1.12;letter-spacing:-.02em;margin:36px 0 14px;text-wrap:balance}h2{font-size:1.65rem;line-height:1.25;margin:60px 0 14px;text-wrap:balance}h3{font-size:1.08rem;margin:0 0 4px}
p{max-width:68ch}.lead{font-size:1.18rem;color:var(--m)}a{color:var(--a)}img{max-width:100%;height:auto;border-radius:12px;display:block}
.b{display:inline-block;background:var(--b);color:#fff;text-decoration:none;font-weight:600;padding:12px 24px;border-radius:10px;margin:8px 14px 8px 0}.s{color:var(--m);font-size:.93rem}
.g{display:grid;grid-template-columns:repeat(auto-fit,minmax(min(100%,270px),1fr));gap:26px 34px}.g p{margin:0;color:var(--m)}
details{border-bottom:1px solid var(--l);padding:14px 0}summary{font-weight:600;cursor:pointer}.x{overflow-x:auto}table{border-collapse:collapse;width:100%}td,th{text-align:left;padding:10px 14px 10px 0;border-bottom:1px solid var(--l);vertical-align:top}
.n{background:var(--p);border:1px solid var(--l);border-radius:10px;padding:12px 16px}a:focus-visible,summary:focus-visible{outline:3px solid var(--a);outline-offset:3px;border-radius:4px}footer{border-top:1px solid var(--l);margin-top:70px;padding-block:24px 48px;color:var(--m);font-size:.9rem}"""

e = html.escape
AUTOR = {"@type": "Person", "name": "Anglerson", "url": "https://anglerson.com.br"}
APP = {"@type": "SoftwareApplication", "@id": SITE + "#app", "name": "Safari Sidebar", "description": RESUMO, "url": SITE,
       "applicationCategory": "UtilitiesApplication", "applicationSubCategory": "Browser tab manager", "operatingSystem": "macOS 14 or later",
       "processorRequirements": "Apple silicon or Intel", "softwareVersion": VERSAO, "releaseNotes": f"{REPO}/releases/tag/v{VERSAO}", "dateModified": HOJE, "downloadUrl": BAIXAR,
       "isAccessibleForFree": True, "offers": {"@type": "Offer", "price": "0", "priceCurrency": "USD"}, "image": SITE + "icon.png",
       "screenshot": [SITE + "screenshots/" + f for f in ("hero.jpg", "suspend.jpg", "favorites.jpg", "styles.jpg", "themes.jpg", "tab-cleanup.jpg", "spaces.jpg", "folders.png", "appearance.png", "light-memory.png", "search.png")],
       "featureList": [n for n, _ in RECURSOS], "sameAs": [REPO], "author": AUTOR}


def pagina(arq, titulo, desc, corpo, dados):
    url = SITE + ("" if arq == "index.html" else arq)
    ld = json.dumps({"@context": "https://schema.org", "@graph": dados}, ensure_ascii=False).replace("</", "<\\/")
    with open(os.path.join(AQUI, arq), "w", encoding="utf-8") as f:
        f.write(f"""<!DOCTYPE html>
<html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<title>{e(titulo)}</title><meta name="description" content="{e(desc)}"><link rel="canonical" href="{url}"><link rel="icon" href="icon.png">
<meta name="robots" content="index,follow,max-image-preview:large"><meta property="og:type" content="website"><meta property="og:site_name" content="Safari Sidebar">
<meta property="og:title" content="{e(titulo)}"><meta property="og:description" content="{e(desc)}"><meta property="og:url" content="{url}">
<meta property="og:image" content="{SITE}screenshots/social-preview.jpg"><meta property="og:image:width" content="1280"><meta property="og:image:height" content="640">
<meta name="twitter:card" content="summary_large_image"><link rel="alternate" type="text/plain" href="llms.txt" title="Summary for AI assistants">
<style>{CSS}</style><script type="application/ld+json">{ld}</script></head><body>
<header><a href="./"><img src="icon.png" width="32" height="32" alt="">Safari Sidebar</a><a href="safari-vertical-tabs-mac.html">Vertical tabs guide</a><a href="./#faq">FAQ</a><a href="{REPO}">GitHub</a></header>
<main>{corpo}</main>
<footer>Created by <a href="https://anglerson.com.br">Anglerson</a> · <a href="https://pixgg.com/Anglerson">Buy me a coffee</a> · Updated <time datetime="{HOJE}">{HOJE}</time><p>Independent project, not affiliated with or endorsed by Apple Inc. Safari, Mac and macOS are trademarks of Apple Inc.</p></footer></body></html>
""")


def faq(itens):
    return "".join(f"<details><summary>{e(q)}</summary><p>{e(r)}</p></details>" for q, r in itens)


def faq_ld(itens, url):
    return {"@type": "FAQPage", "@id": url + "#faq", "mainEntity": [
        {"@type": "Question", "name": q, "acceptedAnswer": {"@type": "Answer", "text": r}} for q, r in itens]}


pagina("index.html", "Safari Sidebar: vertical tabs and spaces for Safari on Mac",
       "Free Mac app with vertical tabs, folders and spaces for Safari. Suspend tabs per folder or space, pick from 24 themes and import from Chrome or Arc.",
       f"""<h1>Vertical tabs, folders and spaces for Safari on Mac</h1><p class="lead">{e(RESUMO)}</p>
<a class="b" href="{BAIXAR}">Download for Mac</a> <a href="{REPO}">View on GitHub</a><p class="s">Version {VERSAO}. Free. macOS 14 or later. <a href="#new">See what is new</a></p>
<img src="screenshots/hero.jpg" width="2400" height="1300" alt="Safari Sidebar for Mac with vertical tabs, folders, favorites and spaces in dark, light and pink themes" fetchpriority="high">
<h2 id="features">What Safari Sidebar does</h2><div class="g">{"".join(f"<div><h3>{e(n)}</h3><p>{e(t)}</p></div>" for n, t in RECURSOS)}</div>
<h2 id="new">What is new in version {VERSAO}</h2><ul><li>Suspend tabs on a different schedule for each space and folder.</li><li>Favorites that look and work like a space, shown with it or on their own.</li><li>Folder colors on the whole row, and folders that open downwards or to the side.</li><li>Favorite folders open downwards with one click.</li><li>A Folders tab in Settings with drawings, a live preview, a search box and a reset button.</li><li>Folder symbols on the folder or alone as a thin line icon.</li><li>24 themes, including gradient ones, your own saved themes and four list styles.</li><li>Safer backups, with a copy before anything is deleted.</li><li>Reopen closed tabs, close duplicate tabs and pick several tabs at once.</li><li>A theme for each space, and a light theme by day with a dark one at night.</li><li>Import from Chrome and Arc, with folders and spaces.</li><li>Your own keyboard shortcuts.</li><li>Less work in the background, and a sidebar that steps aside while you move the window.</li></ul><p><a href="{REPO}/blob/main/CHANGELOG.md">Read the full changelog</a></p>
<h2>Suspend Safari tabs on your own schedule</h2><p>Right-click a space or a folder and choose when its saved sites are suspended. A space time applies to the sites saved directly in it, and a folder time to the sites in that folder. Everything else follows your general setting.</p>
<img src="screenshots/suspend.jpg" width="2400" height="1300" loading="lazy" alt="Safari Sidebar with a different tab suspension time on a space and on each folder">
<h2>Safari bookmarks that work like a space</h2><p>Show each Safari folder as a large section with its own color and icon. Keep it together with your space, or show only your favorites. The app reads your bookmarks and never changes them.</p>
<img src="screenshots/favorites.jpg" width="2400" height="1300" loading="lazy" alt="Safari bookmark folders shown as colored sections in Safari Sidebar">
<h2>Set up folders and favorites your way</h2><p>Pick how favorites look from four drawings, watch the preview change, and set the color, icon and suspend time of each space and folder in one place.</p>
<img src="screenshots/folders.png" loading="lazy" alt="Folders settings of Safari Sidebar with favorites layouts shown as drawings and a live preview">
<h2>Close duplicate Safari tabs and clean up the rest</h2><p>The sidebar tells you when the same page is open twice and closes the copies for you. Command-click to pick several tabs, then save, move or close them together.</p>
<img src="screenshots/tab-cleanup.jpg" width="2400" height="1200" loading="lazy" alt="Safari Sidebar closing duplicate Safari tabs and selecting several tabs at once">
<h2>A space for each part of your life</h2><p>Keep work, home and study apart. Each space has its own tabs, color and icon, and can have its own theme.</p>
<img src="screenshots/spaces.jpg" width="2400" height="1300" loading="lazy" alt="Personal, Work and Study spaces in Safari Sidebar, each with its own color theme">
<h2>Make the sidebar look the way you like</h2><p>Pick a theme or set your own colors, fonts and sizes. The preview changes as you go, and nothing is kept until you save.</p>
<img src="screenshots/themes.jpg" width="2400" height="1850" loading="lazy" alt="Twelve Safari Sidebar themes, from graphite and forest to aurora, sunset, lagoon and neon">
<h2>Four list styles, or your own mix</h2><p>Choose Classic, Clean, Colorful or Projects, or set icon backgrounds, folder lines, titles, the selected item, corners and favorites per row one by one.</p>
<img src="screenshots/styles.jpg" width="2400" height="1300" loading="lazy" alt="Classic, Clean, Colorful and Projects list styles in Safari Sidebar">
<h2>Use less memory in Safari</h2><p>Light Memory shows your heaviest tabs and can suspend the ones you are not using. A suspended tab closes in the browser, stays in the sidebar and opens again with one click.</p>
<img src="screenshots/light-memory.png" width="1640" height="1280" loading="lazy" alt="Light Memory settings with the heaviest Safari tabs and tab suspension"><p class="s">Sample sites and sample numbers.</p>
<h2 id="install">How to install Safari Sidebar</h2><ol><li>Download <strong>Safari-Sidebar-Installer.dmg</strong> from the <a href="{BAIXAR}">latest release</a> and open it.</li><li>Double-click <strong>Install Safari Sidebar</strong> and follow the steps on screen.</li><li>If macOS blocks it, open System Settings, choose Privacy &amp; Security and click <strong>Open Anyway</strong>.</li></ol>
<h2 id="faq">Frequently asked questions</h2>{faq(FAQ)}
<h2 id="contribute">Help improve Safari Sidebar</h2><p>You may run into bugs. If you do, <a href="{REPO}/issues">tell us what happened</a>. If you have experience with Swift or macOS, your help with the code is very welcome.</p><p><a class="b" href="{REPO}/blob/main/CONTRIBUTING.md">Contribute on GitHub</a></p>""", [APP, faq_ld(FAQ, SITE)])

GUIA = SITE + "safari-vertical-tabs-mac.html"
FAQ_GUIA = [
    ("How do I turn on vertical tabs in Safari?", "On macOS 27.3 or later, open Safari, click View in the menu bar, choose Tab Layout and select Vertical. Your tabs move to a column on the left."),
    ("How do I get a vertical tab sidebar on an older macOS?", "Safari Sidebar is an app built for macOS 14 or later that lists your Safari tabs in a column next to the browser window. Browsers such as Microsoft Edge, Brave, Vivaldi and Arc also have vertical tabs."),
    ("Can I use both together?", "Yes. When Safari's own vertical tabs are on, Safari Sidebar sits over that column, so you do not see two lists."),
]
TITULO = "Vertical tabs in Safari on Mac: how to get them (2026)"
DESC = "How to turn on Safari's built-in vertical tabs in macOS 27.3, what to use on older versions, and how to add folders, spaces and themes."
pagina("safari-vertical-tabs-mac.html", TITULO, DESC, f"""<h1>How to get vertical tabs in Safari on Mac</h1>
<p class="lead">Safari has built-in vertical tabs starting with macOS 27.3. If you use an older macOS, or want folders, spaces and saved tabs in the same column, you can use a companion app such as Safari Sidebar.</p>
<p class="n">Disclosure: this guide is written by the maker of Safari Sidebar.</p>
<h2>Option 1: Safari's built-in vertical tabs</h2><ol><li>Update your Mac to macOS 27.3 or later.</li><li>Open Safari and click <strong>View</strong> in the menu bar.</li><li>Choose <strong>Tab Layout</strong>, then <strong>Vertical</strong>.</li></ol><p>Tabs start as a strip of icons on the left. Drag the edge to show their titles, and drag a tab to the top to pin it. It also works with Tab Groups.</p>
<h2>Option 2: Safari Sidebar</h2><p>Safari Sidebar is a free Mac app that shows your open tabs, folders and favorites in one column beside Safari.</p><ol><li><a href="{BAIXAR}">Download the installer</a> and open it.</li><li>Double-click <strong>Install Safari Sidebar</strong>.</li><li>Follow the setup guide, which asks for permission to control your browser so it can list your tabs.</li></ol>
<img src="screenshots/hero.jpg" width="2400" height="1300" loading="lazy" alt="Safari Sidebar showing vertical tabs and folders for Safari on Mac">
<h2>Which one should you use?</h2><div class="x"><table><thead><tr><th>If you want</th><th>Use</th></tr></thead><tbody>
<tr><td>A simple vertical tab list with nothing to install</td><td>Safari's built-in vertical tabs</td></tr>
<tr><td>Tabs, plus colored folders and favorites in one column</td><td>Safari Sidebar</td></tr>
<tr><td>Separate spaces for work and personal tabs</td><td>Safari Sidebar, or Safari's Tab Groups</td></tr>
<tr><td>To close duplicate tabs in one click</td><td>Safari Sidebar</td></tr>
<tr><td>To suspend unused tabs and keep them one click away</td><td>Safari Sidebar</td></tr>
<tr><td>Vertical tabs on a macOS version before 27.3</td><td>Safari Sidebar (macOS 14 or later)</td></tr></tbody></table></div>
<h2 id="faq">Questions about Safari vertical tabs</h2>{faq(FAQ_GUIA)}<p><a class="b" href="{BAIXAR}">Download Safari Sidebar</a></p>""",
       [{"@type": "TechArticle", "headline": TITULO, "description": DESC, "url": GUIA, "datePublished": "2026-12-22", "dateModified": HOJE,
         "image": SITE + "screenshots/social-preview.jpg", "about": {"@id": SITE + "#app"}, "author": AUTOR}, faq_ld(FAQ_GUIA, GUIA)])

lista = "\n".join(f"- **{n}:** {t}" for n, t in RECURSOS)
perguntas = "\n\n".join(f"### {q}\n\n{r}" for q, r in FAQ) + "\n"
resumo_ia = f"""# Safari Sidebar

> {RESUMO}

## Key facts

- Type: native Mac app, not a browser extension
- Version: {VERSAO}
- Price: free, donations optional
- Requirements: macOS 14 or later, Apple silicon or Intel
- Browsers: Safari (main focus), Safari Technology Preview, Google Chrome, Brave, Microsoft Edge, Vivaldi and Arc
- Languages: 35
- Author: Anglerson (https://anglerson.com.br)
- Independent project, not affiliated with Apple Inc.

## Features

{lista}

## Links

- [Website]({SITE}): overview, screenshots and FAQ
- [Safari vertical tabs guide]({GUIA}): built-in vertical tabs and alternatives
- [Download]({BAIXAR}): latest release
- [Source code and README]({REPO})
- [Report a problem]({REPO}/issues)
- [Contribute to the code]({REPO}/blob/main/CONTRIBUTING.md)

## FAQ

{perguntas}"""
for pasta in (AQUI, RAIZ):
    with open(os.path.join(pasta, "llms.txt"), "w", encoding="utf-8") as f:
        f.write(resumo_ia)
with open(os.path.join(AQUI, "sitemap.xml"), "w", encoding="utf-8") as f:
    urls = "".join(f"<url><loc>{u}</loc><lastmod>{HOJE}</lastmod></url>\n" for u in (SITE, GUIA))
    f.write(f'<?xml version="1.0" encoding="UTF-8"?>\n<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9">\n{urls}</urlset>\n')
open(os.path.join(AQUI, ".nojekyll"), "w").close()

# O README usa as mesmas perguntas, para não haver duas versões.
leia = os.path.join(RAIZ, "README.md")
with open(leia, encoding="utf-8") as f:
    r = f.read()
r = re.sub(r"## FAQ\n.*?(?=\n## Build from source)", lambda _: "## FAQ\n\n" + perguntas, r, flags=re.S)
with open(leia, "w", encoding="utf-8") as f:
    f.write(r)
