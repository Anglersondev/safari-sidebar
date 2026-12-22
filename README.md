# Safari Sidebar

Barra lateral leve para o macOS: seus links salvos, pastas, itens fixados e as abas abertas do navegador, a um gesto de distância. “Beira” é só o nome interno do projeto (pasta do código, módulo e identificador). Recriação clean-room guiada pelo mapeamento em [`docs/rea-blueprint.md`](docs/rea-blueprint.md).

| | Referência mapeada | Safari Sidebar |
|---|---|---|
| Pacote | 95 MB | **4,9 MB** (universal, com 35 idiomas) |
| Binário | 80,8 MB | 3,6 MB |
| Dependências | Sentry, PostHog, Sparkle, MLX, transformers, CloudKit | nenhuma |
| Telemetria | sim | **nenhuma** |
| Permissão de Acessibilidade | obrigatória | opcional, só para o navegador |

## Recursos

- Grudada no navegador (padrão): a barra acompanha a janela da frente do Safari ou Chrome e empurra a janela para abrir espaço. Também pode ficar na borda da tela.
- Com as abas verticais do Safari ligadas, a barra fica por cima da faixa de abas dele, logo abaixo da barra de ferramentas, sem tampar a página. A largura a tampar se ajusta em Ajustes.
- Espaços (troque pelo menu ou deslizando no cabeçalho), pastas aninhadas, links, itens fixados com ⌘1…⌘9.
- Abas abertas do Safari, Safari TP, Chrome, Brave, Edge, Vivaldi e Arc: clicar foca a aba, ＋ salva, ✕ fecha.
- **Smart Save** ⌥⌘S salva a aba atual · **Smart Copy** ⇧⌥⌘C copia o link · ⌥⌘T salva todas as abas numa pasta nova.
- **Command Panel** ⌥⌘K: busca aproximada em salvos e abas, abre endereços digitados, pesquisa na web, ações rápidas.
- Arraste links para a barra ou para uma pasta; arraste links entre pastas.
- **Abas salvas e suspensas** (estilo Zen): o que está salvo no espaço fica na barra mesmo fechado no navegador. Aberta = normal; suspensa = esmaecida, sem gastar RAM. O X fecha a aba no navegador, e o site continua guardado.
- **Memória Leve** (porte nativo do userscript do usuário): exceções, sites intensivos, níveis Baixo/Médio/Alto de limpeza de mídia, suspender ou recarregar após 30 s a 60 min, por aba ou por site, protegendo mídia tocando e formulários editados. Suspender aqui fecha a aba de verdade (libera o processo) e a guarda na barra com a posição de rolagem. Painel ⌃⌥R, suspender agora ⌃⌥S. Os Ajustes listam as abas do Safari que mais pesam no momento, com a memória de cada uma.
- **Cores e aparência**: vidro ou sólido, cor de fundo pronta ou qualquer cor, intensidade sobre o vidro, cor de cada espaço e cor de destaque. Na engrenagem e em Ajustes; tudo fica salvo.
- Lixeira de 30 dias, backup diário automático (10 últimos), importação do backup `.ssb` e exportação JSON.
- Light/Dark automático, animações só de opacidade e deslocamento.
- **Favoritos do Safari**: mostra os favoritos do próprio Safari com as pastas dele, só para ler (`FavoritosDoSafari.swift`). O macOS protege esse arquivo: a pessoa libera uma vez em Conectar › Usar. Uma cópia da última leitura fica na pasta de dados, porque a liberação pode acabar ao reiniciar o Mac.
- **Pastas** com cor e ícone (botão direito); passar o mouse abre ao lado, clicar abre embaixo. Um favorito pode ir para a aba já aberta, abrir sempre outra ou usar a aba atual (Ajustes › Geral).
- **Espaços** como no Arc: cada um com as suas abas (`Espacos.swift`, `Historico.swift`), a sua cor e o seu ícone; favoritos em todos. ⌃1 a ⌃9, deslizar com dois dedos, ou arrastar o ícone para mudar a ordem. As abas continuam no Safari: o app só lembra de qual espaço é cada uma.
- **iCloud e backup** (desligado de fábrica): `Safari Sidebar/Macs` no iCloud Drive tem um arquivo por Mac, e `Juncao.swift` junta por item, valendo a mudança mais nova. `Safari Sidebar/Backups` guarda as 10 últimas cópias diárias. Abas suspensas e visitas não saem do Mac. Teste com `BEIRA_ICLOUD_DIR` apontando para outra pasta.
- **Voltar e avançar** funcionam sem ligar opção nenhuma no Safari, para as páginas vistas com o app aberto (`Historico.swift`); com a opção de JavaScript ou a permissão de medir as abas, vale o histórico do próprio Safari.
- **Ícones dos sites**: lidos da página do site, como um navegador, num processo separado que termina em seguida (`--icone`), para não ocupar memória.
- **Nova aba** abre uma barra de busca, como a do Spotlight, ou direto a página do buscador (Ajustes › Geral). A barra mostra as sugestões do buscador escolhido (`Sugestoes.swift`); para isso, o texto digitado vai para ele, sem cookies. Dá para desligar.
- Esquema `safari-sidebar://save?url=…&title=…` para salvar de atalhos ou scripts.

Dados: `~/Library/Application Support/Safari Sidebar/library.json`.

## Instalar

- `./empacotar.sh` gera `build/Safari-Sidebar-Installer.dmg` com um item só: **Install Safari Sidebar**. Dois cliques abrem a janela de instalação, sem Terminal.
- É o próprio app: aberto fora de Aplicativos (ou sem a assinatura local), ele se instala com `instalar.sh`, que vai dentro dele. O script cria uma vez a assinatura "Safari Sidebar local" (num chaveiro próprio em `~/Library/Application Support/Safari Sidebar/assinatura`), assina e copia para Aplicativos. Com ela o Mac reconhece cada versão nova como o mesmo app e mantém as permissões. `./build.sh` também usa essa assinatura quando ela existe.
- Depois vem a configuração guiada (`Assistente.swift`), um passo por tela, que se confere e avança sozinha: controlar o navegador, medir as abas (opcional), JavaScript dos Eventos Apple (opcional) e como a barra fica. Dá para abrir de novo em Ajustes › Permissões.
- A medida das abas usa a permissão que o macOS chama de Acessibilidade (até o 26), Controle do Dispositivo e Acesso a Dados (27.0 a 27.2) ou Ignorar Proteção do Sistema e dos Apps (27.3 em diante). Do 27.3 em diante o app pede só o navegador, nunca o Mac inteiro.
- Desinstalar: Ajustes › Geral › Desinstalar. O app vai para a Lixeira, as permissões são apagadas e as abas salvas só vão junto se a pessoa marcar.

## Compilar

Só precisa das Command Line Tools (não precisa do Xcode):

```bash
./build.sh            # gera "build/Safari Sidebar.app"
swift test            # testes da biblioteca, importador, leitor de abas, barra e configuração guiada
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
  Browser.swift      ponte com os navegadores (AppleScript só fora do Safari)
  Eventos.swift      pedidos diretos ao Safari, sem compilar script
  Peso.swift         memória de cada aba do Safari
  Faxina.swift       solta as janelas fechadas
  HotKeys.swift      atalhos globais (Carbon, sem permissão)
  Favicon.swift      favicons direto do site, com cache
```

## Sobre

Criado por Anglerson · [anglerson.com.br](https://anglerson.com.br)

Gostou? [Doe um café](https://pixgg.com/Anglerson) e ajude a manter o projeto ativo.
