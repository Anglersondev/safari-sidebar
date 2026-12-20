# REA Blueprint — app de barra lateral de navegador (alvo: Supasidebar 1.8.0)

Mapeamento estático feito em 2026-12-20 com **REA 7.1.0** (CLI) sobre `/Applications/supasidebar.app`.
Nada foi executado nem copiado do binário; este documento descreve comportamento observado para orientar uma recriação clean-room (projeto **Beira**).

Legenda: **[O]** observado em Evidence do REA ou no próprio pacote · **[D]** derivado de vários fatos · **[I]** inferência, não confirmada.

## 1. Evidence do REA usada

| Pergunta | Comando REA | Evidence ID (prefixo) | Arquivo |
|---|---|---|---|
| Info.plist, URL schemes, UTTypes | `inspect-plist` | ver `plist.json` | `docs/evidence/plist.json` |
| Mach-O, arquiteturas, load commands | `inspect-macho` | `ev_7751155f…` | `docs/evidence/macho.json` |
| Assinatura e entitlements | `inspect-signature` | `ev_571b32d9…` | `docs/evidence/signature.json` |
| Classes ObjC/Swift, ivars, protocolos | `inspect-native-dispatch-metadata --max-input-bytes 100000000` | `ev_bcf390fe…` | `docs/evidence/dispatch.json`, `classes.txt` |
| Modelo Core Data (`supasidebar10.mom`) | `inspect-keyed-archive` | ver `mom.json` | `docs/evidence/mom.json` |
| Exposição do release | `audit-release-exposure` | `ev_f4b44bd4…` | `docs/evidence/exposure.json` |
| `Assets.car` | `inspect-asset-catalog` | recusado: `file_format_rejected` (magic `BOMStore`) | `docs/evidence/assets.json` |

Limitações declaradas pelo REA que valem aqui: o binário é Swift otimizado; `swift_decls`/`swift_conformances` voltaram vazios, então a lista de tipos vem das classes ObjC-visíveis (633, 271 do próprio app após filtrar SDKs). Tipos Swift puros (structs, enums, views SwiftUI) **não** aparecem; ausência na lista não prova ausência no app.

## 2. Identidade e empacotamento

- App nativo **Swift/AppKit + SwiftUI**, não Electron/WebKit: não há `app.asar` nem bundles JS **[O]**. O REA marcou os checks de Electron/source maps como `unknown`/não aplicáveis **[O]**.
- Binário universal (x86_64 + arm64), slice arm64 ≈ 38,8 MB; pacote total **95 MB** **[O]**.
- `LSUIElement = true`: vive na barra de menus, sem ícone no Dock **[O]**.
- macOS mínimo 14.0 **[O]**. 11 localizações **[O]**.
- Frameworks embutidos: **Sentry**, **Sparkle** (auto-update via appcast no GitHub), **PostHog** (analytics) + PLCrashReporter, **mlx-swift** e **swift-transformers** (ML local), **KeyboardShortcuts** **[O]**. Fonte extra Kalam **[O]**.
- Esquemas: `supasidebar://` e handler alternativo de `http/https` (pode ser escolhido como “navegador” para rotear links) **[O]**. Exporta tipo `.ssb` (JSON) **[O]**.

**Peso:** a maior parte dos 95 MB vem de MLX/transformers, Sentry, PostHog e Sparkle **[D]**. Nenhum deles é necessário para a função central.

## 3. Permissões e entitlements [O]

- Acessibilidade: detectar o mouse na borda da tela e acompanhar janelas do navegador.
- Apple Events com exceções temporárias para ~20 navegadores (Safari, Safari TP, Chrome, Firefox, Edge, Arc, Brave, Vivaldi, Dia, Comet, Kagi, Zen, LibreWolf, Atlas, Wavebox, Orion, Helium, DuckDuckGo…): ler abas abertas, salvar/copiar a página atual, abrir links na janela certa.
- Microfone + reconhecimento de fala: comandos de voz (on-device).
- iCloud/CloudKit (`iCloud.com.supasidebar`) + APNs: sincronização.
- Keychain, arquivos escolhidos pelo usuário (somente leitura).

## 4. Arquitetura (a partir das classes) [O nomes, D papéis]

| Subsistema | Classes observadas | Papel |
|---|---|---|
| Janela lateral | `SidebarWindow`, `SidebarMover`, `SidebarPagination`, `SidebarSelectionModel`, `SidebarFooterDeckModel`, `FloatingButtonWindowManager`, `SnapOverlayView`, `WindowCenterKeeper` | Painel flutuante fixo na borda ou “anexado” à janela do navegador |
| Gatilhos | `MouseTriggerManager`, `SwipeGestureMonitor`, `ShortcutManager`, `MiddleClickCatcher`, `MenuBarManager`, `StageManagerZoneProvider` | Mostrar/ocultar por borda, gesto, atalho global, menu |
| Acompanhar navegador | `BrowserWindowTracker`, `BrowserAXWatcher`, `AXWatcherPool`, `BrowserWindowResizer`, `SmartAttachFrameClock`, `BrowserVisibilityManager` + doc `BrowserWindowFilter.md` | “Smart Attach”: a barra segue a janela do navegador e filtra diálogos, popovers, DevTools |
| Abas ao vivo | `LiveTabsManager`, `LiveTabPolling`, `*TabEnumerator` (Safari, Chrome, Arc, Brave, Edge, Firefox, Vivaldi, Dia, Orion, Comet…), `BrowserScriptWorker`, `TabSwitcher*` | Lista as abas abertas via AppleScript/AX, troca de aba |
| Biblioteca | `Space`, `SupaFolder`, `Link`, `Tag`, `SmartFolder`, `SmartFolderMatcher`, `SpaceTab`, `TrashManager`, `PersistenceController` | Espaços → pastas aninhadas → links; pastas inteligentes por regras; lixeira |
| Command Panel | `CommandPanelManager`, `CommandPanelSearchIndex`, `CommandPanelHistoryResults`, `CommandPanelAIChatManager`, `CommandPanelNoteManager`, `CommandRegistry` | Busca tipo Spotlight sobre salvos, abas, histórico; chat com IA; notas |
| Histórico/importação | `BrowserHistoryReader`, `HistoryDatabase`, `HistoryImportWorker`, `Safari/Chrome/Firefox/HTMLBookmarkImporter`, `ArcSidebarImporter` | Lê histórico SQLite dos navegadores, importa favoritos |
| Pré-visualização | `WebPreviewManager`, `WebPreviewPanel`, `FolderPreviewPanel`, `QuickLookCoordinator`, `FileSystemBrowserWindowManager` | WKWebView de pré-visualização, Quick Look de arquivos |
| Regras de abas | `TabAutoCloseManager`, `TabAutoCloseRuleStore`, `ATCRuleStore`, `ATCSuggestionStore` | Fechar abas automaticamente por regra |
| Sync/backup | `SyncManager`, `TabSyncService`, `AutomaticBackupManager`, `KeychainManager` | CloudKit + backups `.ssb` locais |
| Extras | `MCPBridgeServer`, `AITagSuggestionManager`, `VoiceManager`, `OpenGraphManager`, `FaviconManager`, `LicenseManager`, `AnalyticsManager`, `CrashReporter`, `UpdateManager` | Servidor MCP local, tags por IA, voz, metadados OG, favicons, licença, telemetria |

## 5. Dados locais

- Core Data em SQLite: `~/Library/Application Support/supasidebar/supasidebar.sqlite` (+ WAL), 10 versões de modelo **[O]**.
- Entidades **[O, via `inspect-keyed-archive`]**: `Space`, `SupaFolder`, `Link`, `Tag`, `SmartFolder`, `SpaceTab`.
- Atributos relevantes **[O]**: `id`, `name`, `title`, `url`, `order`, `createdAt`, `lastAccessedAt`, `deletedAt` (lixeira), `linkStatus` (`saved` / `spacePinned`), `linkType` (`web`), `colorHex`, `iconName`, `iconType`, `iconImageData`, `notes`, `aiDescription`, `preferredApplicationBundleID`, `profileBrowser/profileID/profileDirectory` (perfil de navegador por espaço), `conditionsJSON` (pasta inteligente), `share*` (compartilhamento), índices `byOrderIndex`, `byUrlIndex`, `byLastAccessedAtIndex`.
- Exportação `.ssb` **[O, só chaves]**: `{format_version: 2, app_version, exported_at, spaces:[{space_id, space_name, color_hex, icon_name, icon_type, created_at, folders:[{id, name, order, parent_id?}], items:[{title, url, link_type, link_status, order, created_at, last_accessed_at, folderId?, folderName?, folderPath?}]}]}`.

## 6. Estados de UI e microinterações (das strings `Localizable.strings`, 155 chaves) [O]

- **Posição:** borda da tela ou **Attached** (segue o navegador). Motion do Smart Attach: *Tight / Balanced / Loose*.
- **Visibilidade:** sempre visível, ao encostar o mouse na borda, ou só por atalho. “Changes apply immediately”.
- **Tamanho/conteúdo:** barra completa ou faixa compacta; rodapé com *Live Tabs*, *Recent Tabs*.
- **Ações:** *Smart Save* (salva a aba ou item do Finder em foco), *Smart Copy* (copia a URL do navegador em foco), salvar todas as abas abertas numa pasta nova, atalhos numéricos para itens fixados, *Preferred Browser* por link.
- **Command Panel:** buscar e abrir página salva com Return.
- **Onboarding** em níveis com tarefas que se marcam sozinhas.
- **Segurança de dados:** cópia de recuperação antes de apagar pasta, backup automático, “Restore Backup”, reparo de pastas órfãs.

## 7. O que a recriação (Beira) mantém, corta e melhora

Mantém (núcleo): painel lateral flutuante com vibrancy; gatilho de borda + atalho global; Espaços → pastas → links; itens fixados com ⌘1–9; Live Tabs do Safari e navegadores Chromium; Smart Save / Smart Copy; salvar todas as abas; Command Panel (⌘K) sobre salvos + abas; lixeira; Light/Dark automático; importar `.ssb` e exportar JSON.

Corta (peso e privacidade): Sentry, PostHog, Sparkle, MLX/transformers (IA local), CloudKit, voz, licença, servidor MCP, Core Data. Persistência vira **um JSON** em Application Support com gravação atômica e backup rotativo.

Melhora: zero telemetria; binário só arm64/universal pequeno (meta < 3 MB); sem permissão de Acessibilidade para o modo “borda” (usa `NSEvent` global de movimento, que não exige AX); permissão de Apple Events pedida só ao abrir Live Tabs; animações só com `opacity`/`transform` (via `NSAnimationContext` em `alphaValue` e frame do painel).

## 8. Unknowns

- Detalhes de layout exatos (paddings, raio) ficam no `Assets.car` e nas views SwiftUI, que o REA não decodificou (`file_format_rejected`, e tipos Swift puros fora do metadata ObjC). A Beira usa as métricas padrão da HIG (raio 12, padding 8/12, linha 28 pt).
- Protocolo do `MCPBridgeServer` e regras de `SmartFolder.conditionsJSON` não foram mapeados (fora do escopo da recriação).
- Comportamento em runtime não foi observado; tudo acima é estático.
