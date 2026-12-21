# Beira

Barra lateral leve para o macOS: seus links salvos, pastas, itens fixados e as abas abertas do navegador, a um gesto de distância. Recriação clean-room guiada pelo mapeamento em [`docs/rea-blueprint.md`](docs/rea-blueprint.md).

| | Referência mapeada | Beira |
|---|---|---|
| Pacote | 95 MB | **1,4 MB** (universal) |
| Binário | 80,8 MB | 1,3 MB |
| Dependências | Sentry, PostHog, Sparkle, MLX, transformers, CloudKit | nenhuma |
| Telemetria | sim | **nenhuma** |
| Permissão de Acessibilidade | obrigatória | não precisa |

## Recursos

- Grudada no navegador (padrão): a barra acompanha a janela da frente do Safari ou Chrome e empurra a janela para abrir espaço. Também pode ficar na borda da tela.
- Com as abas verticais do Safari ligadas, a barra fica por cima da faixa de abas dele, logo abaixo da barra de ferramentas, sem tampar a página. A largura a tampar se ajusta em Ajustes.
- Espaços (troque pelo menu ou deslizando no cabeçalho), pastas aninhadas, links, itens fixados com ⌘1…⌘9.
- Abas abertas do Safari, Safari TP, Chrome, Brave, Edge, Vivaldi e Arc: clicar foca a aba, ＋ salva, ✕ fecha.
- **Smart Save** ⌥⌘S salva a aba atual · **Smart Copy** ⇧⌥⌘C copia o link · ⌥⌘T salva todas as abas numa pasta nova.
- **Command Panel** ⌥⌘K: busca aproximada em salvos e abas, abre endereços digitados, pesquisa na web, ações rápidas.
- Arraste links para a barra ou para uma pasta; arraste links entre pastas.
- **Abas salvas e suspensas** (estilo Zen): o que está salvo no espaço fica na barra mesmo fechado no navegador. Aberta = normal; suspensa = esmaecida, sem gastar RAM. A lua 🌙 suspende na hora.
- **Memória Leve** (porte nativo do userscript do usuário): exceções, sites intensivos, níveis Baixo/Médio/Alto de limpeza de mídia, suspender ou recarregar após 30 s a 60 min, por aba ou por site, protegendo mídia tocando e formulários editados. Suspender aqui fecha a aba de verdade (libera o processo) e a guarda na barra com a posição de rolagem. Painel ⌃⌥R, suspender agora ⌃⌥S.
- **Cores e aparência**: vidro ou sólido, cor de fundo pronta ou qualquer cor, intensidade sobre o vidro, cor de cada espaço e cor de destaque. Na engrenagem e em Ajustes; tudo fica salvo.
- Lixeira de 30 dias, backup diário automático (10 últimos), importação do backup `.ssb` e exportação JSON.
- Light/Dark automático, animações só de opacidade e deslocamento.
- Esquema `beira://save?url=…&title=…` para salvar de atalhos ou scripts.

Dados: `~/Library/Application Support/Beira/library.json`.

## Instalar

- Dois cliques em `instalador/Instalar Beira.command` (compila a partir do código) ou no mesmo arquivo dentro de `build/Beira-Instalador.dmg` (gerado por `./empacotar.sh`, já com o app pronto).
- O instalador cria uma vez a assinatura local "Beira local" (num chaveiro próprio em `~/Library/Application Support/Beira/assinatura`), assina o app, instala em `/Applications` e abre os Ajustes na aba **Permissões**, que pede uma por uma as que faltam: controlar o navegador, Acessibilidade e JavaScript dos Eventos Apple.
- Com a assinatura local, o Mac reconhece cada versão nova como o mesmo app e mantém as permissões. `./build.sh` também usa essa assinatura quando ela existe.
- `instalador/Desinstalar Beira.command` manda o app para a Lixeira, apaga as permissões e pergunta se apaga as abas salvas.

## Compilar

Só precisa das Command Line Tools (não precisa do Xcode):

```bash
./build.sh            # gera build/Beira.app
swift test            # 6 testes da biblioteca, importador e leitor de abas
```

`BEIRA_DATA_DIR=/tmp/x .build/release/Beira --snapshot docs/screenshots` renderiza as capturas em `docs/screenshots/`.

## Estrutura

```
Sources/Beira/
  App.swift          entrada, menu da barra, ajustes
  Panels.swift       painel lateral, Command Panel, toast (AppKit)
  SidebarView.swift  interface da barra (SwiftUI)
  CommandView.swift  Command Panel
  Store.swift        biblioteca JSON, busca, lixeira, import/export
  Browser.swift      ponte AppleScript com os navegadores
  HotKeys.swift      atalhos globais (Carbon, sem permissão)
  Favicon.swift      favicons direto do site, com cache
```
