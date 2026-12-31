#!/usr/bin/env python3
"""Valida os metadados, links internos e imagens antes de publicar o GitHub Pages."""
import json
import plistlib
import re
import xml.etree.ElementTree as ET
from html.parser import HTMLParser
from pathlib import Path
from urllib.parse import urljoin, urlparse

raiz = Path(__file__).resolve().parents[1]
docs = raiz / "docs"
site = "https://anglersondev.github.io/safari-sidebar/"
info = plistlib.loads((raiz / "Resources/Info.plist").read_bytes())
versao = info["CFBundleShortVersionString"]
instalador = f"https://github.com/Anglersondev/safari-sidebar/releases/download/v{versao}/Safari-Sidebar-Installer.dmg"
mapa = {u.text for u in ET.parse(docs / "sitemap.xml").iterfind(".//{*}loc")}
paginas = {site + ("" if f.name == "index.html" else f.name): f for f in docs.glob("*.html")}
assert mapa == set(paginas), "sitemap.xml desatualizado"

class Leitor(HTMLParser):
    def __init__(self, arquivo):
        super().__init__()
        self.tags = []
        self.feed(arquivo.read_text(encoding="utf-8"))

    def handle_starttag(self, tag, atributos):
        self.tags.append((tag, dict(atributos)))

    def atributos(self, nome):
        return [a for tag, a in self.tags if tag == nome]

telas = {url: Leitor(f) for url, f in paginas.items()}
for url, tela in telas.items():
    assert len(tela.atributos("h1")) == 1
    assert [a["href"] for a in tela.atributos("link") if a.get("rel") == "canonical"] == [url]
    assert any(a.get("name") == "description" and a.get("content") for a in tela.atributos("meta"))
    ids = [a["id"] for _, a in tela.tags if "id" in a]
    assert len(ids) == len(set(ids)), url
    if url in (site, site + "pt-br.html"):
        opcoes = [a for a in tela.atributos("input") if a.get("name") == "strip"]
        assert [a["id"] for a in opcoes if "checked" in a] == ["strip-icon"], url
        assert {a["id"] for a in opcoes} == {"strip-icon", "strip-folders", "strip-hidden"}, url
        for opcao in opcoes:
            assert opcao["type"] == "radio"
            assert any(a.get("for") == opcao["id"] for a in tela.atributos("label")), opcao
            modo = opcao["id"].removeprefix("strip-")
            assert any(a.get("class") == modo and a["src"] == f"screenshots/space-{modo}.png"
                       and a.get("alt") for a in tela.atributos("img")), modo
        marcas = [a for a in tela.atributos("input") if a.get("name") == "marker"]
        assert [a["id"] for a in marcas if "checked" in a] == ["mark-line"], url
        assert {a["id"] for a in marcas} == {"mark-line", "mark-dot", "mark-none", "mark-color"}, url
        sufixo = "-pt-br" if url.endswith("pt-br.html") else ""
        for marca in marcas:
            assert marca["type"] == "radio" and any(a.get("for") == marca["id"] for a in tela.atributos("label"))
            tipo = marca["id"].removeprefix("mark-")
            imagem = f"screenshots/open-{tipo}{sufixo}.png"
            assert any(a.get("class") == tipo and a.get("alt") and a["src"] == imagem
                       for a in tela.atributos("img")), imagem
    for source in tela.atributos("source"):
        assert (docs / source["srcset"]).is_file(), source
    for img in tela.atributos("img"):
        assert "alt" in img and (docs / img["src"]).is_file(), img
    for _, a in tela.tags:
        if "href" not in a:
            continue
        destino = urljoin(url, a["href"])
        if not destino.startswith(site):
            continue
        caminho, _, ancora = destino.partition("#")
        assert caminho in telas or (docs / caminho[len(site):]).is_file(), destino
        if ancora:
            assert any(x.get("id") == ancora for _, x in telas[caminho].tags), destino
    texto = paginas[url].read_text(encoding="utf-8")
    grafo = json.loads(re.search(r'<script type="application/ld\+json">(.*?)</script>', texto)[1])["@graph"]
    for item in grafo:
        if item["@type"] == "SoftwareApplication":
            assert item["softwareVersion"] == versao and item["downloadUrl"] == instalador
            assert all((docs / foto[len(site):]).is_file() for foto in item["screenshot"])
        if item["@type"] == "FAQPage":
            assert len(item["mainEntity"]) == len(tela.atributos("summary"))
assert (raiz / "llms.txt").read_bytes() == (docs / "llms.txt").read_bytes()
readme = (raiz / "README.md").read_text(encoding="utf-8")
for link in re.findall(r'(?:src="|\]\()([^")]+)', readme):
    if not urlparse(link).scheme and not link.startswith("#"):
        assert (raiz / link).is_file(), link
for arquivo in [*paginas.values(), raiz / "README.md", raiz / "llms.txt"]:
    conteudo = arquivo.read_text(encoding="utf-8")
    assert instalador in conteudo and "Safari-Sidebar-Installer-build" not in conteudo, arquivo
print(f"v{versao} · {len(paginas)} páginas, links, imagens, sitemap, JSON-LD e llms.txt válidos")
