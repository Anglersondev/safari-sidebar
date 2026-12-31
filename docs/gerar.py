#!/usr/bin/env python3
"""Gera o site bilíngue, sitemap, llms.txt e perguntas do README a partir da versão do app."""
from html import escape as e
from pathlib import Path
import json
import plistlib
import re

DOCS = Path(__file__).resolve().parent
RAIZ = DOCS.parent
SITE = "https://anglersondev.github.io/safari-sidebar/"
REPO = "https://github.com/Anglersondev/safari-sidebar"
INFO = plistlib.loads((RAIZ / "Resources/Info.plist").read_bytes())
VERSAO = INFO["CFBundleShortVersionString"]
DATA = "2026-12-31"
RELEASE = f"{REPO}/releases/tag/v{VERSAO}"
DMG = f"{REPO}/releases/download/v{VERSAO}/Safari-Sidebar-Installer.dmg"
GUIA = "safari-vertical-tabs-mac.html"
PT = "pt-br.html"
AUTOR = {"@type": "Person", "name": "Anglerson", "url": "https://anglerson.com.br"}
RESUMO = ("Safari Sidebar is a free, native Mac app that puts vertical tabs, saved sites, folders and spaces beside Safari. "
          "It runs on macOS 14 or later on Apple silicon and Intel Macs and supports 35 languages.")
FAQ = [
    ("How do I see which saved sites are open in Safari?", "Click ••• next to Work or one of its folders and choose Open sites in this space. Line adds a small stroke beside the icon, Dot uses a dot and No marker hides both. Choose Marker color for a different accent. Favorites keep their own appearance."),
    ("What is Safari Sidebar?", RESUMO),
    ("How do I get vertical tabs in Safari on Mac?", "Install Safari Sidebar, open Safari and allow Automation during setup. The app lists your open tabs beside the browser window. Use Option–Command–B to show or collapse the sidebar."),
    ("Is Safari Sidebar a Safari extension?", "It runs as a separate Swift app. You keep using Safari, its window and your existing profiles. Spaces organize tabs inside the sidebar and share your browser’s cookies."),
    ("Can I organize Safari tabs like Arc spaces?", "Create a space for each project and give it a name, icon and color. Move tabs between spaces, save related sites in folders and keep shared favorites at the top. Each space can have its own theme."),
    ("How can I open a saved site in a new Safari tab every time?", "In Settings → Folders → When clicking a site in a space, select Always open a new tab. Each click creates a regular tab below New tab. The saved site stays in its folder as a shortcut. This setting applies across spaces and leaves Favorites unchanged."),
    ("How do I hide the Work icon and folders in the collapsed sidebar?", "In Settings → Sidebar, choose Collapse to icons. Expand the sidebar and open Work → ••• → Space in the collapsed sidebar. Choose Space icon (default), Folders or Hide. This applies to all spaces. Hide leaves Favorites and tabs visible and keeps all saved sites. To bring the icons back, use ••• beside Work or any folder in the expanded sidebar, or right-click + in the collapsed sidebar."),
    ("How do I expand Safari bookmark folders in the sidebar?", "Open Settings → Folders and select List for Favorites. Click any folder to expand it below the title. Its subfolders also expand in place. The Space layout control works independently for saved sites."),
    ("How do I keep open tabs visible below long folders?", "Set Favorites height and Space height to Compact to scroll inside each section. Choose Show All to scroll through expanded folders and open tabs together."),
    ("Can I color only the folder header?", "Yes. In Settings → Folders → Apply folder color to, select Folder only. Icons adds a thin color guide and matching icon backgrounds. Background tints the sites inside each folder. Suspended sites keep full text contrast."),
    ("Can I set a different background for each folder?", "Right-click a folder and choose Color and icon. Folder color controls the header. Background color applies to the sites inside. Choose No background for neutral rows or Default to inherit the shared setting. These choices are stored in the app’s library."),
    ("How do I hide the recently closed tabs list?", "Right-click New tab or + and turn off Show closed tabs, or use Settings → General. This hides the clock and Reopen closed tab menu. Shift–Option–Command–T still works. Your search history preference stays the same."),
    ("Can I keep only the tab icons visible in Safari?", "In Settings → Sidebar, choose Collapse to icons. Hover over the icons to expand the panel. Move away and it returns to icons after 0.15, 0.35 or 1 second. Choose Always open to keep the titles visible."),
    ("How do I resize the Safari sidebar?", "Choose Compact, Normal or Large in Settings → Sidebar for the open panel. Use Appearance → Sidebar for the icon strip, border thickness and color. The sliders cover 220–380 pt open and 44–92 pt collapsed. With Cover Safari’s vertical tabs enabled on the left, Safari’s own strip sets the minimum width."),
    ("How do I use Safari history in New Tab?", "Select Address bar · Safari under Settings → General and enable Show history in New Tab. Click + to open a tab and focus Safari’s own address bar. Safari decides which recent visits and suggestions appear for your profile. This mode uses Accessibility and requires no history file."),
    ("How do I turn off history and keep Google suggestions?", "Right-click New tab or + and turn off Show history in New Tab. Safari Sidebar opens its own field near the toolbar with Google search and optional suggestions in your Mac’s language and region. Local matches are hidden. Browser history recording stays unchanged."),
    ("How do I disable online autocomplete?", "Turn off Search suggestions in Settings → General for the app’s field. For Safari’s address bar, use Safari’s own search settings. Submitting a query still opens your search engine."),
    ("How do I reopen a closed tab or close duplicates?", "Use Shift–Option–Command–T to reopen the last closed tab. The clock beside New tab lists recent closures. Close copies keeps one tab for each address and prefers the active copy."),
    ("How can I reduce background activity without closing ChatGPT?", "In Settings → Light Memory, enable Save memory without closing anything and select High. Choose Never for suspension and check any tab, site or folder rules. With JavaScript from Apple Events enabled, the app slows new short timers and skips rendering hidden ChatGPT panels where supported. It keeps the network connection open and defers cleanup when it detects an active response, draft or attachment. Safari controls how much memory the page retains."),
    ("Can Safari Sidebar reduce memory use?", "Suspending a tab closes it in the browser and keeps a link in the sidebar. Opening it again reloads the page. Automatic suspension skips a page when it cannot check for activity. Manual suspension asks for confirmation in that case. Save edits first."),
    ("Can I set suspension times by folder?", "Right-click a space or folder and choose a delay or Never. The space rule applies to sites saved directly in it. A folder rule applies to its own saved sites. A specific tab or website rule takes priority."),
    ("Can I import bookmarks?", "You can connect Safari favorites for read-only access. Settings → General also supports importing Chrome bookmarks and Arc spaces and folders."),
    ("What does iCloud sync include?", "Optional iCloud Drive sync shares spaces, folders, favorites, saved sites and each folder’s color and background across Macs. Layout preferences stay on the Mac. New cloud copies omit suspended tabs, last-opened dates, scroll positions and media positions. The New Tab history list stays in memory."),
    ("How do automatic iCloud backups work?", "Turn on Sync with iCloud in Settings → General. While the app runs, it syncs library changes and keeps a dated copy each day, plus snapshots before deletions. Look for Saved to iCloud to confirm the upload. The Mac keeps local backups too."),
    ("How do I restore a Safari Sidebar backup?", "In Settings → General → Backup copy, select Restore and pick a date marked Mac or iCloud. Undo restore brings back the previous library. The app keeps ten recent daily copies, then up to eight weekly and twelve monthly copies, plus up to fifteen snapshots before deletions."),
    ("Which browsers does it support?", "Safari is the primary browser. The app can also list tabs from Safari Technology Preview, Chrome, Brave, Microsoft Edge, Vivaldi and Arc. Browser-specific capabilities vary."),
    ("What network connections does the app make?", "The app requests icons from websites, checks GitHub for updates if enabled, and sends eligible typed queries to the search engine when suggestions are enabled. Suggestion requests use an ephemeral session without cookies. Optional sync uses your iCloud Drive. The app has no analytics or account."),
    ("Is Safari Sidebar free?", "Yes. The Mac installer and source code are on GitHub. Donations are optional."),
    ("Why does macOS show a warning?", "The installer is not notarized by Apple. Download from the official GitHub release and check the file digest before opening. If you trust the download, look for Open Anyway in System Settings → Privacy & Security."),
]
FAQ_PT = [
    ("Quais sites salvos estão abertos no Safari?", "Clique em ••• ao lado do Work ou de uma pasta e escolha Sites abertos no espaço. Escolha Traço, Ponto ou Sem marca. Em Cor da marca, mantenha Neutra ou escolha uma cor. Os Favoritos continuam como estão."),
    ("O que é o Safari Sidebar?", "É um app gratuito para Mac que reúne abas verticais, favoritos, pastas e espaços ao lado do Safari. Funciona em Macs com Apple silicon e Intel, a partir do macOS 14. A interface está disponível em 35 idiomas."),
    ("Como abrir os sites do Work sempre em uma nova aba?", "Em Ajustes → Pastas → Ao clicar em um site do espaço, escolha Sempre abrir nova aba. Cada clique cria uma guia normal abaixo de Nova aba. O site salvo continua na pasta como atalho. O ajuste vale para todos os espaços e é independente dos Favoritos."),
    ("Como ocultar a maleta do Work e as pastas na barra recolhida?", "Em Ajustes → Barra lateral, escolha Recolher para ícones. Abra a barra e vá em Work → ••• → Espaço na barra recolhida. Escolha Ícone do espaço (padrão), Pastas ou Ocultar. A escolha vale para todos os espaços. Ocultar mantém os Favoritos e as abas à vista e preserva os sites salvos. Para voltar a mostrar os ícones, use ••• ao lado do Work ou de uma pasta na barra aberta, ou clique com o botão direito em + na barra recolhida."),
    ("Como abrir as pastas para baixo?", "Em Ajustes → Pastas, escolha Lista para os favoritos ou para o espaço. Clique na pasta para expandir ali mesmo. As subpastas também ficam na barra, mesmo ao passar o mouse."),
    ("Como manter as abas abertas à vista?", "Em Altura dos favoritos e Altura do espaço, escolha Compacta para rolar dentro de cada seção. Mostrar Tudo deixa as pastas crescerem junto com o conteúdo."),
    ("Posso deixar a cor só no título da pasta?", "Sim. Em Ajustes → Pastas → Onde aplicar a cor, escolha Só na pasta. Ícones colore a linha lateral e o fundo dos ícones. Fundo aplica uma cor suave aos sites da pasta. Até os sites suspensos mantêm o texto com contraste total."),
    ("Como mudar só o fundo de uma pasta?", "Clique com o botão direito na pasta e abra Cor e ícone. Cor da pasta controla o cabeçalho. Cor do fundo vale para os sites dentro dela. Sem fundo deixa as linhas neutras. Padrão volta a seguir o ajuste geral."),
    ("Como esconder as abas fechadas?", "Clique com o botão direito em Nova aba ou + e desative Mostrar abas fechadas. A opção também fica em Ajustes → Geral. O relógio e o menu Reabrir aba fechada somem. O atalho ⇧⌥⌘T continua funcionando e o histórico da busca fica como estava."),
    ("Como deixar só os ícones das abas?", "Em Ajustes → Barra lateral, escolha Recolher para ícones. Passe o mouse sobre a faixa para abrir a barra. Ao afastar o mouse, ela volta aos ícones em 0,15, 0,35 ou 1 segundo. Sempre aberta mantém os títulos à vista."),
    ("Como ajustar o tamanho da barra?", "Escolha Compacta, Normal ou Grande. Em Barra lateral, ajuste a largura aberta de 220 a 380 pt. Em Aparência, ajuste a faixa de 44 a 92 pt e escolha a cor e a espessura da borda. Com a cobertura das abas verticais ligada à esquerda, a faixa do Safari define a largura mínima."),
    ("Como mostrar o histórico do Safari na Nova aba?", "Em Ajustes → Geral, escolha Barra de endereço · Safari e ative Mostrar histórico na Nova aba. Clique em + para abrir a aba com o endereço em foco. O Safari controla as sugestões e visitas recentes do perfil. Esse modo usa a permissão de Acessibilidade e dispensa a conexão ao arquivo de histórico."),
    ("Desligar o histórico abre uma aba anônima?", "Não. Clique com o botão direito em Nova aba ou + e desative Mostrar histórico na Nova aba. O app oferece só a busca e as sugestões opcionais do Google no idioma do Mac. O navegador mantém o modo de privacidade atual."),
    ("Como desativar as sugestões do Google?", "Para o campo do app, desative Sugestões de pesquisa em Ajustes → Geral. Para o campo do Safari, use os ajustes de busca do navegador. Pressionar Enter ainda abre a pesquisa."),
    ("Como recuperar uma aba fechada?", "Use ⇧⌥⌘T ou clique no relógio ao lado de Nova aba na barra lateral. O relógio dentro do campo de busca do app controla o histórico."),
    ("O que vai para o iCloud?", "Com a sincronização ligada, o app compartilha espaços, pastas, favoritos, sites salvos e as cores de cada pasta. As preferências de visualização ficam no Mac. As novas cópias na nuvem deixam de fora as abas suspensas, a última abertura, a rolagem e a posição da mídia. A lista da Nova aba fica só na memória."),
    ("Como funciona o backup automático no iCloud?", "Ative Sincronizar com o iCloud em Ajustes → Geral. Com o app aberto, as alterações da biblioteca são sincronizadas. O app mantém cópias diárias e cópias antes de exclusões. A indicação Salvo no iCloud confirma o envio. O Mac também mantém cópias locais."),
    ("Como restaurar um backup?", "Em Ajustes → Geral → Cópia de segurança, escolha Restaurar e selecione uma data marcada como Mac ou iCloud. Use Desfazer a restauração para voltar à biblioteca anterior."),
    ("Como reduzir a atividade do ChatGPT sem fechar a aba?", "Em Ajustes → Memória Leve, ative Economizar memória sem fechar nada e escolha Alto. Selecione Nunca para suspender abas e confira as regras por aba, site ou pasta. Com JavaScript dos Eventos Apple ativado, o app espaça novos temporizadores curtos e reduz a renderização dos painéis ocultos do ChatGPT, quando possível. A conexão permanece aberta. Ao detectar uma resposta em andamento, rascunho ou anexo, o app adia a limpeza. O Safari controla quanta memória a página mantém."),
    ("O que acontece ao suspender uma aba?", "A página fecha no navegador e fica disponível na barra para recarregar. Salve o que estiver editando. Se o app não conseguir verificar a atividade, ele pula a suspensão automática e pede confirmação na manual."),
    ("Por que o macOS mostra um aviso?", "O instalador ainda não foi notarizado pela Apple. Baixe pelo GitHub oficial e confira o resumo SHA-256. Se confiar na origem do arquivo, procure Abrir Mesmo Assim nos Ajustes do Sistema, em Privacidade e Segurança."),
]

def dados_app(resumo, url, idioma):
    return {"@type": "SoftwareApplication", "@id": SITE + "#app", "name": "Safari Sidebar", "description": resumo,
            "url": SITE, "mainEntityOfPage": url, "inLanguage": idioma, "applicationCategory": "UtilitiesApplication",
            "applicationSubCategory": "Browser tab manager", "operatingSystem": "macOS 14 or later",
            "processorRequirements": "Apple silicon or Intel", "softwareVersion": VERSAO, "releaseNotes": RELEASE,
            "dateModified": DATA, "downloadUrl": DMG, "isAccessibleForFree": True,
            "offers": {"@type": "Offer", "price": "0", "priceCurrency": "USD", "url": RELEASE},
            "image": SITE + "screenshots/hero.jpg", "screenshot": [SITE + "screenshots/" + nome for nome in
            ("sidebar-light.png", "sidebar-dark.png", "sidebar-settings-pt-br.png" if idioma == "pt-BR" else "sidebar-settings.png",
             "space-icon.png", "space-folders.png", "space-hidden.png",
             "open-line-pt-br.png" if idioma == "pt-BR" else "open-line.png",
             "space-tab-pt-br.png" if idioma == "pt-BR" else "space-tab.png",
             "sidebar-border.png", "sidebar-width.png", "search-pt-br.png" if idioma == "pt-BR" else "search.png",
             "google-pt-br.png" if idioma == "pt-BR" else "google.png", "folders-pt-br.png" if idioma == "pt-BR" else "folders.png", "folder-layouts.jpg", "folder-colors.jpg", "folder-picker-pt-br.png" if idioma == "pt-BR" else "folder-picker.png", "themes.jpg", "light-memory.png")],
            "sameAs": [REPO], "author": AUTOR}

def faq(perguntas):
    return "".join(f"<details><summary>{e(q)}</summary><p>{e(r)}</p></details>\n" for q, r in perguntas)

def pagina(nome, titulo, descricao, corpo, dados, perguntas=()):
    pt = nome == PT
    t = lambda en, br: br if pt else en
    idioma = t("en", "pt-BR")
    url = SITE + ("" if nome == "index.html" else nome)
    if perguntas:
        dados.append({"@type": "FAQPage", "@id": url + "#faq", "inLanguage": idioma, "mainEntity": [
            {"@type": "Question", "name": q, "acceptedAnswer": {"@type": "Answer", "text": r}} for q, r in perguntas]})
    ld = json.dumps({"@context": "https://schema.org", "@graph": dados}, ensure_ascii=False).replace("</", "<\\/")
    alternativos = "" if nome == GUIA else f"""<link rel="alternate" hreflang="en" href="{SITE}">
<link rel="alternate" hreflang="pt-BR" href="{SITE}{PT}"><link rel="alternate" hreflang="x-default" href="{SITE}">"""
    inicio = t("./", PT)
    (DOCS / nome).write_text(f"""<!doctype html>
<html lang="{idioma}">
<head>
<meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<title>{e(titulo)}</title><meta name="description" content="{e(descricao)}">
<link rel="canonical" href="{url}">{alternativos}
<link rel="icon" href="icon.png"><link rel="stylesheet" href="site.css">
<link rel="sitemap" type="application/xml" href="{SITE}sitemap.xml">
<link rel="alternate" type="text/plain" href="llms.txt" title="Safari Sidebar in plain text">
<meta name="robots" content="index,follow,max-image-preview:large">
<meta property="og:type" content="{'article' if nome == GUIA else 'website'}"><meta property="og:site_name" content="Safari Sidebar">
<meta property="og:title" content="{e(titulo)}"><meta property="og:description" content="{e(descricao)}">
<meta property="og:url" content="{url}"><meta property="og:locale" content="{t('en_US','pt_BR')}">
<meta property="og:image" content="{SITE}screenshots/social-preview.jpg"><meta property="og:image:width" content="1280"><meta property="og:image:height" content="640">
<meta property="og:image:alt" content="{t('Safari Sidebar in three color themes','Safari Sidebar em três temas')}">
<meta name="twitter:card" content="summary_large_image">
<script type="application/ld+json">{ld}</script>
</head>
<body>
<a class="skip" href="#main">{t('Skip to content','Ir para o conteúdo')}</a>
<header><a class="brand" href="{inicio}"><img src="icon.png" width="40" height="40" alt="">Safari Sidebar</a>
<nav><a class="wide" href="{inicio}#features">{t('Features','Recursos')}</a><a class="wide" href="{GUIA}">{t('Guide','Guia em inglês')}</a>
<a class="wide" href="{inicio}#faq">FAQ</a><a href="{REPO}">GitHub ↗</a><a class="lang" href="{t(PT,'./')}" lang="{t('pt-BR','en')}" aria-label="{t('Português do Brasil','English')}">{t('PT-BR','English')}</a></nav></header>
<main id="main">{corpo}</main>
<footer><div><span>{t('Created by','Criado por')} <a href="https://anglerson.com.br">Anglerson</a> · v{VERSAO}</span>
<nav><a href="{REPO}/issues">{t('Report a bug','Relatar um erro')}</a><a href="{REPO}/blob/main/CONTRIBUTING.md">{t('Contribute','Contribuir')}</a>
<a href="https://pixgg.com/Anglerson">{t('Buy me a coffee','Doe um café')}</a></nav></div>
<small>{t('Independent project. Safari and macOS are trademarks of Apple Inc.','Projeto independente. Safari e macOS são marcas da Apple Inc.')} · <time datetime="{DATA}">{DATA}</time></small></footer>
</body></html>
""", encoding="utf-8")

def inicio(pt=False):
    t = lambda en, br: br if pt else en
    nome = t("index.html", PT)
    perguntas = FAQ_PT if pt else FAQ
    titulo = t("Safari Sidebar – Vertical tabs and spaces for Safari on Mac", "Safari Sidebar – Abas verticais e espaços para Safari no Mac")
    desc = t("Add a compact vertical tab sidebar to Safari on Mac. Expand icons on hover, organize tabs in folders and spaces, and sync saved sites with iCloud. Free for macOS 14+.",
             "Organize abas do Safari com pastas, favoritos e espaços. Pesquise no histórico, suspenda abas e sincronize sites pelo iCloud. Grátis para macOS 14 ou superior.")
    itens = [
        (t("Folders and favorites","Pastas e favoritos"), t("Keep essential sites above your tabs. Connect Safari bookmarks or import folders from Chrome and spaces from Arc.","Deixe os sites mais usados no topo. Conecte os favoritos do Safari ou importe pastas do Chrome e espaços do Arc."), "folders.png"),
        (t("Close duplicate tabs","Feche abas duplicadas"), t("Keep the active copy. Select several tabs with Command or Shift and save them together in a folder.","Mantenha a aba ativa. Selecione várias com Command ou Shift e salve todas em uma pasta."), "tab-cleanup.jpg"),
        (t("Suspend idle tabs","Suspenda abas ociosas"), t("Give each folder a delay or choose Never. Suspended pages close and stay in the sidebar as links you can reload.","Defina um tempo por pasta ou escolha Nunca. As páginas suspensas fecham e ficam na barra para você recarregar."), "suspend.jpg"),
        (t("24 themes","24 temas"), t("Save a custom border, icon strip width and colors. Assign separate themes for day and night.","Salve a cor e a espessura da borda e a largura da faixa. Escolha temas diferentes para o dia e a noite."), "themes.jpg"),
        (t("Keyboard shortcuts","Atalhos de teclado"), t("Search open tabs and saved sites with ⌥⌘K. Reopen the last closed tab with ⇧⌥⌘T.","Use ⌥⌘K para buscar abas e sites salvos. Reabra a última aba fechada com ⇧⌥⌘T."), "shortcuts.png"),
        (t("Local and iCloud backups","Backups no Mac e no iCloud"), t("Choose a dated copy from your Mac or iCloud Drive. Undo a restore if you picked the wrong day.","Escolha uma cópia do Mac ou do iCloud Drive pela data. Se escolher o dia errado, desfaça a restauração."), None),
    ]
    recursos = ""
    for h, p, foto in itens:
        link = "screenshots/" + foto if foto else "#faq"
        acao = t("View screenshot","Ver captura") if foto else t("Backup FAQ","Dúvidas sobre backups")
        recursos += f'<div><h3>{h}</h3><p>{p}</p><a href="{link}" aria-label="{acao} · {h}">{acao} ↗</a></div>\n'
    corpo = f"""
<div class="hero">
<div class="copy">
<a class="eyebrow" href="#sidebar">{t("New in","Versão")} {VERSAO} · {t("Choose your sidebar icons","Escolha os ícones da barra")} ↓</a>
<h1>{t('Vertical tabs for Safari on Mac','Abas verticais para o Safari no Mac')}</h1>
<p>{t("Keep tabs, folders and favorites beside Safari. Hover over the icons to expand your sidebar, or keep tab titles visible all day.","Mantenha abas, pastas e favoritos ao lado do Safari. Passe o mouse nos ícones para abrir a barra ou deixe os títulos sempre à vista.")}</p>
<div class="actions"><a class="button" href="{DMG}"><svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M12 3v12m-5-5 5 5 5-5M4 16v4h16v-4"/></svg>{t('Download for Mac','Baixar para Mac')}</a>
<a href="#install">{t('How to install','Como instalar')} ↓</a></div>
<small>{t("Free","Grátis")} · macOS 14+ · Apple silicon {t('and','e')} Intel · 35&nbsp;{t("languages","idiomas")}</small>
</div>
<div class="stage">
<img src="screenshots/sidebar-light.png" width="496" height="1320" fetchpriority="high" alt="{t('Light Safari Sidebar with pinned sites and colored folders','Barra clara com favoritos e pastas coloridas')}">
<img src="screenshots/sidebar-dark.png" width="496" height="1320" fetchpriority="high" alt="{t('Dark Safari Sidebar with open tabs and space switcher','Barra escura com abas abertas e seletor de espaços')}">
</div></div>
<section class="feature reverse" id="folders"><div class="copy">
<span class="eyebrow">{t("Favorites and spaces","Favoritos e espaços")}</span><h2>{t("Open a folder and keep your tabs in view","Abra as pastas sem perder as abas de vista")}</h2>
<p>{t("Choose a layout for each section. Expand a folder in place with List, browse sites in a grid with Icons or choose Open to the side for a separate panel.","Escolha como cada seção aparece. Lista expande as pastas para baixo. Ícones organiza os sites em uma grade. Abrir ao lado mostra um painel separado.")}</p>
<p>{t("Choose Compact to scroll inside a section or Show All to see expanded folders together. Keep the color on the folder header, behind the icons or across the background.","Use Compacta para rolar dentro de cada seção ou Mostrar Tudo para ver as pastas expandidas juntas. Deixe a cor só no título, atrás dos ícones ou no fundo dos sites.")}</p>
<p>{t("To give one folder its own background, right-click it and choose","Para escolher um fundo diferente para uma pasta, clique nela com o botão direito e abra")} <a href="screenshots/{t('folder-picker.png','folder-picker-pt-br.png')}">{t('Color and icon','Cor e ícone')}</a>.</p>
<p><a href="screenshots/{t('folders.png','folders-pt-br.png')}">{t("See folder settings","Veja os ajustes de pastas")} →</a> · <a href="screenshots/folder-colors.jpg">{t("Compare folder colors","Compare as cores")} →</a></p></div>
<div class="preview layouts" role="group" aria-label="{t('Compare folder layouts','Compare as pastas')}">
<input name="layout" type="radio" id="list" checked><label for="list">{t("List","Lista")}</label>
<input name="layout" type="radio" id="icons"><label for="icons">{t("Icons","Ícones")}</label>
<input name="layout" type="radio" id="all"><label for="all">{t("Show All","Mostrar Tudo")}</label>
<figure>
<img class="list" src="screenshots/accordion.png" width="496" height="1320" loading="lazy" alt="{t('Nested folders with colored guides above open tabs','Pastas com guias coloridas acima das abas abertas')}">
<img class="icons" src="screenshots/icon-grid.png" width="496" height="1320" loading="lazy" alt="{t('Grid of icons inside a folder in dark mode','Grade de ícones dentro da pasta no modo escuro')}">
<img class="all" src="screenshots/all-folders.png" width="496" height="1320" loading="lazy" alt="{t('All expanded space folders and saved links in one list','Todas as pastas expandidas e sites salvos em uma lista')}">
</figure></div></section>
<section class="feature" id="new">
<div class="copy"><span class="eyebrow">{t("New Tab","Nova aba")} · {VERSAO}</span>
<h2>{t("Pick up a search where you left off","Retome uma pesquisa de onde parou")}</h2>
<p>{t("Click + to open a tab with Safari’s address bar in focus. Safari suggests recent visits from your current profile. No history file is required.","Clique em + para abrir a nova aba na barra de endereço do Safari. Ele sugere as visitas recentes do perfil atual sem precisar conectar o arquivo de histórico.")}</p>
<p>{t("Prefer the app’s field? Choose Address bar · Safari Sidebar in General to search your tabs and saved sites. Turn off Show history in New Tab to use only Google suggestions in your Mac’s language.","Prefere o campo do app? Escolha Barra de endereço · Safari Sidebar em Geral para buscar abas e sites salvos. Desative Mostrar histórico na Nova aba para usar só sugestões do Google no idioma do Mac.")}</p>
<p>{t("To hide the closed tabs list, right-click New tab and turn off Show closed tabs. The reopen shortcut still works.","Para esconder a lista de abas fechadas, clique com o botão direito em Nova aba e desative Mostrar abas fechadas. O atalho para reabrir continua funcionando.")}</p>
<small><a href="{RELEASE}">{t("Read release notes","Notas da versão")} ↗</a></small></div>
<div class="preview" role="group" aria-label="{t('Compare New Tab modes','Comparar os modos da busca')}">
<input name="mode" type="radio" id="on" checked><label for="on">{t("With history","Com histórico")}</label>
<input name="mode" type="radio" id="off"><label for="off">{t("Google only","Só Google")}</label>
<figure><img class="on" src="screenshots/{t('search.png','search-pt-br.png')}" width="1280" height="{t(758,582)}" alt="{t('Weather suggestions with a matching visit from history','Sugestões de clima com uma página do histórico')}">
<img class="off" src="screenshots/{t('google.png','google-pt-br.png')}" width="1280" height="{t(670,494)}" alt="{t('Google suggestions without local history','Sugestões do Google sem o histórico local')}"></figure>
</div></section>
<section class="feature reverse" id="sidebar"><div class="copy">
<span class="eyebrow">{t("Collapsed sidebar","Barra recolhida")}</span><h2>{t("Choose which icons stay visible","Escolha os ícones que ficam à vista")}</h2>
<p>{t("In <strong>Settings → Sidebar</strong>, choose <strong>Collapse to icons</strong>. Hover over the icons to expand the sidebar.","Em <strong>Ajustes → Barra lateral</strong>, escolha <strong>Recolher para ícones</strong>. Passe o mouse nos ícones para abrir a barra.")}</p>
<p>{t("Open <strong>Work → ••• → Space in the collapsed sidebar</strong>. The same menu appears beside each folder. Your choice applies to all spaces.","Abra <strong>Work → ••• → Espaço na barra recolhida</strong>. O mesmo menu aparece ao lado de cada pasta. Sua escolha vale para todos os espaços.")}</p>
<p>{t("To bring back hidden icons, use <strong>•••</strong> beside Work in the expanded sidebar or right-click <strong>+</strong> in the collapsed sidebar. Your saved sites stay in place.","Para recuperar os ícones, use <strong>•••</strong> ao lado do Work na barra aberta ou clique com o botão direito em <strong>+</strong> na barra recolhida. Os sites salvos continuam no lugar.")}</p>
<small>{t("View sidebar settings","Ver ajustes da barra")} · <a href="screenshots/{t('sidebar-settings.png','sidebar-settings-pt-br.png')}">{t("Light","Claro")}</a> · <a href="screenshots/{t('sidebar-settings-dark.png','sidebar-settings-dark-pt-br.png')}">{t("Dark","Escuro")}</a> · <a href="screenshots/{t('sidebar-hidden.png','sidebar-hidden-pt-br.png')}">{t('Hide selected','Ocultar selecionado')}</a></small>
</div>
<div class="preview strip" id="strip-preview" role="radiogroup" aria-label="{t('Preview space icons in the collapsed sidebar','Prévia dos ícones do espaço na barra recolhida')}">
<input type="radio" name="strip" id="strip-icon" checked>
<label for="strip-icon"><strong>{t("Space icon","Ícone do espaço")} <span>{t("Default","Padrão")}</span></strong>
<small>{t("Show one briefcase for Work and all its folders.","Uma maleta representa o Work e todas as suas pastas.")}</small></label>
<input type="radio" name="strip" id="strip-folders">
<label for="strip-folders"><strong>{t("Folders","Pastas")}</strong>
<small>{t("Show each top-level folder in its own color.","Cada pasta principal aparece com sua própria cor.")}</small></label>
<input type="radio" name="strip" id="strip-hidden">
<label for="strip-hidden"><strong>{t("Hide","Ocultar")}</strong>
<small>{t("Hide Work and its folders. Keep Favorites and tabs visible.","Oculte o Work e suas pastas. Os Favoritos e as abas continuam à vista.")}</small></label>
<figure>
<img class="icon" src="screenshots/space-icon.png" width="104" height="840" loading="lazy" alt="{t('Work briefcase between Favorites and the plus button','Maleta do Work entre os Favoritos e o botão de mais')}">
<img class="folders" src="screenshots/space-folders.png" width="104" height="840" loading="lazy" alt="{t('Green Work folder below Favorites','Pasta verde do Work abaixo dos Favoritos')}">
<img class="hidden" src="screenshots/space-hidden.png" width="104" height="840" loading="lazy" alt="{t('Favorites and tabs with the space and folders hidden','Favoritos e abas com o espaço e as pastas ocultos')}">
</figure></div>
</section>
<section class="feature" id="spaces"><div class="copy">
<span class="eyebrow">{t('Spaces','Espaços')}</span><h2>{t("Separate projects at a glance","Um espaço para cada projeto")}</h2>
<p>{t("Keep design references in Work and travel plans in Personal. Each space has its own tabs, theme, color and icon. Shared favorites stay within reach.","Separe as referências de design do trabalho e os planos da próxima viagem. Cada espaço tem abas, tema, cor e ícone próprios. Os favoritos ficam disponíveis em todos.")}</p>
<p>{t("Compare the two views of Design review in Work. By default, the folder highlights the active page. Choose Always open a new tab to keep the link as a shortcut. Each click adds a separate tab below New tab.","Compare as duas formas de abrir Design review no Work. Por padrão, a pasta destaca a página ativa. Com Sempre abrir nova aba, o link salvo vira um atalho. Cada clique cria uma guia abaixo de Nova aba.")}</p>
<p>{t("Choose ••• → When clicking a site in a space beside Work or a folder. This applies to all spaces. Favorites have their own setting.","Ao lado do Work ou de uma pasta, escolha ••• → Ao clicar em um site do espaço. Isso vale para todos os espaços. Os Favoritos têm um ajuste próprio.")}</p>
<p><a href="screenshots/spaces.jpg">{t("Compare three spaces","Compare três espaços")}</a> · <a href="{GUIA}">{t("Set up vertical tabs in Safari","Leia o guia em inglês")} →</a></p></div>
<div class="preview layouts" role="group" aria-label="{t('Compare how a saved site opens','Compare como um site salvo abre')}">
<input name="space" type="radio" id="grouped" checked><label for="grouped">{t("In the folder","Na pasta")}</label>
<input name="space" type="radio" id="regular"><label for="regular">{t("In a new tab","Em nova aba")}</label>
<figure>
<img class="grouped" src="screenshots/{t('space-grouped.png','space-grouped-pt-br.png')}" width="496" height="1140" loading="lazy" alt="{t('Design review selected in the Projects folder in Work','Design review selecionado na pasta Projects do Work')}">
<img class="regular" src="screenshots/{t('space-tab.png','space-tab-pt-br.png')}" width="496" height="1140" loading="lazy" alt="{t('Design review open below New tab with its shortcut still in Projects','Design review aberto abaixo de Nova aba com o atalho na pasta Projects')}">
</figure></div>
</section>
<section class="feature reverse" id="open-sites">
<div class="copy">
<span class="eyebrow">{t("Open sites","Sites abertos")}</span>
<h2>{t("Which sites are still open?","Quais sites continuam abertos?")}</h2>
<p>{t("Look at Design review in Work. The small line beside its icon means the page is open in the background. Team calendar is the active tab. Project notes is saved for later.", "Veja o site Design review no Work. O traço ao lado do ícone indica que a página está aberta em segundo plano. Team calendar é a aba atual. Project notes está salvo para depois.")}</p>
<p>{t("Click <strong>•••</strong> beside Work or a folder and choose <strong>Open sites in this space</strong>. Pick Line, Dot or No marker. Want a little color? Change <strong>Marker color</strong> without tinting the row.", "Clique em <strong>•••</strong> ao lado do Work ou de uma pasta e abra <strong>Sites abertos no espaço</strong>. Escolha Traço, Ponto ou Sem marca. Use <strong>Cor da marca</strong> para mudar só esse detalhe.")}</p>
<p>{t("This setting applies to all spaces. In an icon grid, the line sits below the icon. Favorites stay as they are.", "A escolha vale para todos os espaços. Na grade, o traço fica embaixo do ícone. Os Favoritos continuam como estão.")}</p>
<p><a href="screenshots/{t('folders.png','folders-pt-br.png')}">{t("See the controls in Settings → Folders","Ver os controles em Ajustes → Pastas")} →</a></p>
</div>
<div class="preview layouts markers" role="radiogroup" aria-label="{t('Compare markers on the same open site', 'Compare as marcas no mesmo site aberto')}">
<input name="marker" type="radio" id="mark-line" checked><label for="mark-line">{t("Line","Traço")}</label>
<input name="marker" type="radio" id="mark-dot"><label for="mark-dot">{t("Dot","Ponto")}</label>
<input name="marker" type="radio" id="mark-color"><label for="mark-color">{t("Custom color","Com cor")}</label>
<input name="marker" type="radio" id="mark-none"><label for="mark-none">{t("No marker","Sem marca")}</label>
<figure>
<img class="line" src="screenshots/{t('open-line.png','open-line-pt-br.png')}" width="496" height="980" loading="lazy" alt="{t('A neutral line beside Design review','Traço neutro ao lado de Design review')}">
<img class="dot" src="screenshots/{t('open-dot.png','open-dot-pt-br.png')}" width="496" height="980" loading="lazy" alt="{t('A small dot on the Design review icon','Um ponto no ícone de Design review')}">
<img class="color" src="screenshots/{t('open-color.png','open-color-pt-br.png')}" width="496" height="980" loading="lazy" alt="{t('A green line beside Design review','Traço verde ao lado de Design review')}">
<img class="none" src="screenshots/{t('open-none.png','open-none-pt-br.png')}" width="496" height="980" loading="lazy" alt="{t('Design review is open with its marker hidden','Design review aberto com a marca oculta')}">
</figure></div>
</section>
<section id="features"><h2>{t("Tools for a busy tab bar","Como organizar suas abas")}</h2><div class="grid">{recursos}</div></section>
<section class="install" id="install"><div><span class="eyebrow">Safari Sidebar {VERSAO}</span><h2>{t("Install on macOS","Instale no macOS")}</h2></div>
<div><ol>
<li><a href="{RELEASE}">{t("Open the GitHub release","Abra a versão no GitHub")}</a> {t("and download","e baixe")} <strong>Safari-Sidebar-Installer.dmg</strong>.</li>
<li>{t("Open the disk image and double-click","Abra a imagem de disco e clique duas vezes em")} <strong>Install Safari Sidebar</strong>.</li>
<li>{t("Follow the setup guide and allow Automation for the browser you want to use.","Siga o assistente e permita a Automação para o navegador escolhido.")}</li>
</ol><small>{t("The installer is not notarized by Apple. Review the release and its SHA-256 digest before opening.","O instalador ainda não foi notarizado pela Apple. Confira a versão e o resumo SHA-256 antes de abrir.")}</small></div></section>
<section id="faq"><h2>{t('Frequently asked questions','Perguntas frequentes')}</h2>{faq(perguntas)}</section>"""
    app = dados_app(perguntas[0][1], SITE + (PT if pt else ""), t("en", "pt-BR"))
    pagina(nome, titulo, desc, corpo, [app], perguntas)

inicio()
inicio(True)

TITULO = "How to set up vertical tabs in Safari on Mac with Safari Sidebar"
DESC = "Install Safari Sidebar on macOS 14 or later. Organize Safari tabs in folders and spaces, customize New Tab search and restore saved sites from iCloud Drive."
pagina(GUIA, TITULO, DESC, f"""
<article class="article">
<a href="./">← Safari Sidebar</a>
<p class="eyebrow">Mac guide · v{VERSAO}</p>
<h1>{TITULO}</h1>
<p class="intro">Use this guide to keep a vertical list of tabs beside your Safari window and save pages in project folders. It covers the companion app made by Anglerson.</p>
<h2>1. Connect Safari</h2>
<ol><li>On a Mac running macOS 14 or later, <a href="{RELEASE}">open the official release</a>. Review the installation notes and download Safari-Sidebar-Installer.dmg.</li>
<li>Open the disk image and double-click <strong>Install Safari Sidebar</strong>.</li>
<li>Open Safari. Select it in the setup guide and allow Automation when prompted. If tabs do not appear, check <strong>Settings → Permissions</strong> in Safari Sidebar.</li>
<li>Press <kbd>⌥⌘B</kbd> to show or collapse the sidebar. In <strong>Settings → Sidebar</strong>, choose its side and when it should appear.</li></ol>
<h3>Choose a compact or always-open sidebar</h3>
<p>In <strong>Settings → Sidebar</strong>, choose <strong>Collapse to icons</strong>. Hover to expand and select Fast (0.15 seconds), Normal (0.35 seconds) or Slow (1 second) for the return to icons. <strong>Always open</strong> keeps the full list visible.</p>
<p>Set the open width in Sidebar. Under <strong>Appearance → Sidebar</strong>, adjust the icon strip width, border color and thickness from 0 to 6 pt. Use More options → Collapsed sidebar to resize the icons themselves. Save your changes. Keep the sidebar on the left and enable <strong>Cover Safari’s vertical tabs</strong> to cover the native strip. Allow Accessibility for automatic measurement.</p>
<picture><source media="(prefers-color-scheme: dark)" srcset="screenshots/sidebar-border.png"><img src="screenshots/sidebar-width.png" loading="lazy" alt="Icon strip width, border colors and a live preview in Appearance"></picture>
<p>Settings and setup have an opaque background for legibility. You can still choose glass or a solid fill for the sidebar itself. When you switch away from the browser, the app unloads the hidden sidebar views after three seconds.</p>
<h2>2. Make a space for a project</h2>
<p>Click the plus at the bottom and create a space named Work. Pick a color and icon. In the browser, open a project page and press <kbd>⌥⌘S</kbd> to save it. Close the tab. The saved site stays in your space for later.</p>
<p>By default, clicking a saved site takes you to its open tab. To keep the site as a shortcut, go to <strong>Settings → Folders → When clicking a site in a space</strong> and choose <strong>Always open a new tab</strong>. Click it twice. You should see two regular tabs below New tab and one shortcut in Work.</p>
<p>Look for the short line beside a saved site to see whether it is still open. Click <strong>••• → Open sites in this space</strong> beside Work or a folder to switch to a dot or hide the marker. <a href="./#open-sites">Compare the three choices</a>. Changing the color affects only the marker.</p>
<p>Expand the sidebar and open <strong>Work → ••• → Space in the collapsed sidebar</strong>. You can also use <strong>•••</strong> beside a folder. The setting applies to all spaces.</p>
<ul>
<li><strong>Space icon</strong> (default) groups the sites under one icon, such as the Work briefcase.</li>
<li><strong>Folders</strong> shows the top-level folders. A dot marks an open site and the highlight follows the active tab.</li>
<li><strong>Hide</strong> removes the space icon and folders from the collapsed sidebar. Favorites and tabs stay visible and all saved sites remain in the expanded sidebar.</li>
</ul>
<p>To restore the icons, use <strong>•••</strong> beside Work in the expanded sidebar or right-click <strong>+</strong> in the collapsed sidebar. <a href="./#sidebar">Compare all three options</a>.</p>
<p>Add a folder for reference material and drag saved sites into it. Use favorites for sites that you want in every space. Spaces share browser data such as cookies.</p>
<p>In Settings → Folders, choose List to expand a folder underneath its title. Choose Icons for a grid or Open to the side for a separate panel. Favorites and spaces can use different layouts. Compact lets each section scroll independently. Show All lets folders grow.</p>
<p>Under Apply folder color to, use Folder only for neutral site rows. Icons adds matching icon backgrounds and a thin vertical guide. Background applies a light tint to each folder’s sites. <a href="screenshots/folder-colors.jpg">Compare the three color options</a>.</p>
<p>To hide recently closed tabs, turn off Show closed tabs in General or right-click New tab. Shift–Option–Command–T still reopens the most recent tab.</p>
<p>Right-click a folder and choose <a href="screenshots/folder-picker.png">Color and icon</a> to set the header and site background separately. Choose No background to remove a tint from one folder. Default returns to the shared setting.</p>
<img src="screenshots/folders.png" loading="lazy" alt="Safari Sidebar folder layouts, colors and a live sidebar preview">
<h2>3. Choose what appears in New Tab</h2>
<p>In <strong>Settings → General → When clicking New Tab</strong>, choose <strong>Address bar · Safari</strong> and leave history on. The + button opens a real Safari tab and focuses its address bar. Safari controls recent matches, suggestions and the search engine. Allow Accessibility for the native commands.</p>
<p>Choose <strong>Address bar · Safari Sidebar</strong> for the app’s field near the toolbar. It also opens if Safari’s New Tab command is unavailable. Press Tab to complete a suggestion. Optionally connect Safari’s History.db under General for read-only matches from up to 500 recent visits.</p>
<p>Right-click + and turn off <strong>Show history in New Tab</strong> for Google-only results in the app’s field. This leaves browser privacy settings unchanged. Turn off <strong>Search suggestions</strong> to stop online completions there. The separate shortcut <kbd>⌥⌘K</kbd> still finds open tabs and saved sites.</p>
<img src="screenshots/settings.png" loading="lazy" alt="General settings for Safari’s address bar and the New Tab history switch">
<h2>4. Reduce clutter and memory use</h2>
<p>Choose <strong>Close copies</strong> to keep a single copy of a repeated address. Use <kbd>⇧⌥⌘T</kbd> to reopen your last closed tab. For pages you want later, save your work and choose Suspend. The page closes in the browser and reloads when you open it again.</p>
<p>Right-click a folder to choose a delay or Never. Automatic suspension needs access to check the page. If the check fails, the app skips that tab.</p>
<h2>5. Restore your library</h2>
<p>Under <strong>Settings → General</strong>, switch on iCloud sync if you want the same saved sites on other Macs. Wait for the saved status. Sync also propagates deletions.</p>
<p>To recover an older library, choose <strong>Backup copy → Restore</strong> and pick a Mac or iCloud entry. Check your spaces before editing. <strong>Undo restore</strong> returns to the previous library. Use Export for a separate copy before a large reorganization.</p>
<p><a href="./#faq">Read the privacy and backup FAQ</a> · <a href="{REPO}/issues">Report a problem</a></p>
<a class="button" href="{DMG}">Download Safari Sidebar {VERSAO}</a></article>""",
       [{"@type": "TechArticle", "headline": TITULO, "description": DESC, "url": SITE + GUIA, "datePublished": "2026-12-22",
         "dateModified": DATA, "inLanguage": "en", "image": SITE + "screenshots/hero.jpg", "about": {"@id": SITE + "#app"}, "author": AUTOR}])

perguntas = "\n\n".join(f"### {q}\n\n{r}" for q, r in FAQ)
resumo = f"""# Safari Sidebar

> {RESUMO}

Version {VERSAO} was released on 2026-12-30. The installer was updated on {DATA}. Anglerson develops this independent project. The app runs alongside the browser. Apple did not develop it.

## Official links

- [Product and screenshots]({SITE})
- [Compare open site markers in a Safari space]({SITE}#open-sites)
- [Compare Space icon, Folders and Hide in the collapsed sidebar]({SITE}#sidebar)
- [Space icon (default)]({SITE}screenshots/space-icon.png) · [Folders]({SITE}screenshots/space-folders.png) · [Hide]({SITE}screenshots/space-hidden.png)
- [Site em português]({SITE}{PT})
- [Set up vertical tabs in Safari on Mac]({SITE}{GUIA})
- [Download Safari Sidebar {VERSAO} for macOS]({DMG})
- [Release notes and checksum]({RELEASE})
- [Latest release]({REPO}/releases/latest)
- [Swift source code and README]({REPO})
- [Changes by version]({REPO}/blob/main/CHANGELOG.md)
- [Report an issue]({REPO}/issues)
- [Contributing guide]({REPO}/blob/main/CONTRIBUTING.md)

## Questions

{perguntas}
"""
for pasta in (DOCS, RAIZ):
    (pasta / "llms.txt").write_text(resumo, encoding="utf-8")
urls = "".join(f"<url><loc>{SITE}{nome}</loc><lastmod>{DATA}</lastmod></url>\n" for nome in ("", PT, GUIA))
(DOCS / "sitemap.xml").write_text(f'<?xml version="1.0" encoding="UTF-8"?>\n<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9">\n{urls}</urlset>\n', encoding="utf-8")
(DOCS / ".nojekyll").touch()
leia = RAIZ / "README.md"
texto = re.sub(r"## FAQ\n.*?(?=\n## Build from source)", lambda _: "## FAQ\n\n" + perguntas + "\n", leia.read_text(encoding="utf-8"), flags=re.S)
leia.write_text(texto, encoding="utf-8")
