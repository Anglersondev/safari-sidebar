<div align="center">

<img src="docs/icon.png" alt="" width="80">

# Safari Sidebar

**Vertical tabs, folders and spaces for Safari on Mac**

[**Download 1.1.2 for macOS**](https://github.com/Anglersondev/safari-sidebar/releases/download/v1.1.2/Safari-Sidebar-Installer.dmg) · [Website](https://anglersondev.github.io/safari-sidebar/) · [Português do Brasil](https://anglersondev.github.io/safari-sidebar/pt-br.html) · [Release notes](https://github.com/Anglersondev/safari-sidebar/releases/tag/v1.1.2)

Free · macOS 14+ · Apple silicon and Intel · 35 languages

<img src="docs/screenshots/hero.jpg" alt="Vertical Safari tabs, favorite sites and project folders in three sidebar themes" width="100%">

</div>

Safari Sidebar is a native Swift app that puts a vertical tab manager beside your Safari window. Group research in folders, separate projects into spaces and keep favorite sites visible across spaces. Close a saved tab in Safari and its link stays in the sidebar for later.

[Installation](#install) · [New in 1.1.2](#new-in-112) · [Organize tabs](#organize-safari-tabs) · [Shortcuts](#keyboard-shortcuts) · [Backup and restore](#backup-and-restore) · [Privacy](#privacy) · [FAQ](#faq) · [Build](#build-from-source)

## Install

1. Download **[Safari-Sidebar-Installer.dmg](https://github.com/Anglersondev/safari-sidebar/releases/download/v1.1.2/Safari-Sidebar-Installer.dmg)** from the official GitHub release. If you installed an earlier copy of 1.1.2, run this installer to get the latest fixes. The app only announces changes to the version number.
2. Open the disk image and double-click **Install Safari Sidebar**.
3. Open Safari and follow the setup guide. Allow **Automation** so the app can list and switch tabs. See **Settings → Permissions** if the sidebar stays empty.
4. Press **⌥⌘B** to show or collapse the sidebar. Choose its position and when it appears in **Settings → Sidebar**.

> [!IMPORTANT]
> The installer is not notarized by Apple. Review the source and compare the SHA-256 digest with the release notes. If you trust the download and macOS blocks it, look for **Open Anyway** in **System Settings → Privacy & Security**.

The app runs beside Safari and needs no browser extension. To remove it, choose **Settings → General → Uninstall**. Deleting saved sites and settings is a separate choice.

## New in 1.1.2

### See which saved sites are open

A short line beside a site icon means the page is open in Safari. It stays visible when you switch tabs and disappears when you close the last matching tab in that space. In the icon grid the line sits below the icon.

Click **•••** beside **Work** or a folder and choose **Open sites in this space**. Choose **Line** (default), **Dot** or **No marker**. **Marker color** starts neutral and can use a color of your choice. The setting applies to all spaces and leaves Favorites unchanged.

| Line | Dot | Custom color | No marker |
| :---: | :---: | :---: | :---: |
| <img src="docs/screenshots/open-line.png" width="200" alt="Neutral line beside Design review"> | <img src="docs/screenshots/open-dot.png" width="200" alt="Dot on the Design review icon"> | <img src="docs/screenshots/open-color.png" width="200" alt="Green line beside Design review"> | <img src="docs/screenshots/open-none.png" width="200" alt="Design review open without a marker"> |

[Try the markers](https://anglersondev.github.io/safari-sidebar/#open-sites) · [See Settings → Folders](docs/screenshots/folders.png)

### Show or hide the Work icon

Click **•••** beside **Work** or any folder inside it. Choose **Space in the collapsed sidebar**. The same three choices are in **Settings → Sidebar** and **Settings → Folders** when **Collapse to icons** is on.

| Space icon · Default | Folders | Hide |
| :---: | :---: | :---: |
| One briefcase represents Work. | Each top-level folder gets its own icon. | Hide both Work and its folders. |
| <img src="docs/screenshots/space-icon.png" width="42" alt="One Work briefcase under Favorites"> | <img src="docs/screenshots/space-folders.png" width="42" alt="A green Work folder under Favorites"> | <img src="docs/screenshots/space-hidden.png" width="42" alt="Favorites and the plus button with no Work icons"> |

**To bring the icons back**, expand the sidebar and use **•••** again, or right-click **+** and choose **Space in the collapsed sidebar → Space icon**. This setting applies to all spaces on this Mac. It leaves your saved links, Favorites and regular tabs in place.

[Try the three views](https://anglersondev.github.io/safari-sidebar/#sidebar) · [See Hide selected](docs/screenshots/sidebar-hidden.png)

### Open a saved site in a new Safari tab

Click **•••** beside the space or a folder and choose **When clicking a site in a space**. You can also find it in [Settings → Folders](docs/screenshots/folders.png). Favorites have their own setting.

| Choice | Where the page appears |
| --- | --- |
| **Go to the tab if it’s open** (default) | The saved site represents the open page inside its folder. Click again to switch to it. |
| **Always open a new tab** | Every click adds a regular tab below **New tab**, even for the same URL. The saved site stays in its folder as a shortcut. |
| **Open in the current tab** | The page replaces the one you’re viewing. |

| Grouped in Work | Opened as a regular tab |
| --- | --- |
| <img src="docs/screenshots/space-grouped.png" width="220" alt="Design review selected in the Projects folder"> | <img src="docs/screenshots/space-tab.png" width="220" alt="Design review selected below New tab, with its shortcut still in Projects"> |

[Try the two layouts on the website](https://anglersondev.github.io/safari-sidebar/#spaces).

### Open folders without losing your tabs

Choose **Settings → Folders**. Set **Favorites layout** and **Space layout** independently. For example, keep pinned sites as icons and project folders in a list.

| Layout | What happens |
| --- | --- |
| **List** | Click a folder or its chevron to expand it in place. Nested folders stay in the sidebar, even on hover. |
| **Icons** | See saved sites in a grid. Expand a named folder to see its icons. |
| **Open to the side** | Click the section title to open a panel. Enable hover in Folders if you prefer. |

Choose **Compact** to scroll inside each section and keep open tabs in reach. **Show All** lets expanded folders grow with the sidebar. You can also right-click the section title to change its layout.

<img src="docs/screenshots/folder-layouts.jpg" alt="Compact lists with folder color guides, a grid of site icons and expanded folders in Show All" width="100%">

### Choose where folder colors appear

In **Settings → Folders → Apply folder color to**, choose **Folder only** for a colored header and neutral rows. **Icons** adds a thin guide and matching icon backgrounds. **Background** softly shades the sites in each folder. Subfolders use their own color. Suspended site titles keep full contrast, and long names end in an ellipsis.

<img src="docs/screenshots/folder-colors.jpg" alt="The same folders with color on headers only, behind icons and behind saved sites" width="100%">

To give one folder its own background, right-click it and choose [**Color and icon…**](docs/screenshots/folder-picker.png). Set **Folder color** for the header and **Background color** for its sites. Choose **No background** to keep that folder neutral or **Default** to follow the shared setting. The same controls work with connected Safari bookmark folders. Safari Sidebar stores these choices in its own library.

### Hide the recently closed tabs list

Right-click **New tab** or **+** and turn off **Show closed tabs**. You can also change it in [Settings → General](docs/screenshots/settings.png). The clock and the **Reopen closed tab** menu disappear. **⇧⌥⌘T** still reopens the last tab. This setting leaves search history and the in-memory list intact.

### Choose how the sidebar opens

In **Settings → Sidebar**, choose **Collapse to icons** or **Always open**. Hover over the icons to see the full list. Move away to return to your icons after 0.15, 0.35 or 1 second. The **+** button opens a new tab from either layout.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/screenshots/sidebar-settings-dark.png">
  <img src="docs/screenshots/sidebar-settings.png" alt="Sidebar modes, collapse delay and space icon options" width="760">
</picture>

| Customize | Where to find it |
| --- | --- |
| Open panel, 220–380 pt | Sidebar → Open sidebar size |
| Icon strip, 44–92 pt | Appearance → [Sidebar](docs/screenshots/sidebar-width.png) |
| Border, 0–6 pt and custom color | Appearance → [Sidebar in dark mode](docs/screenshots/sidebar-border.png) |

Pick **Compact**, **Normal** or **Large**, then adjust the sliders. Save your theme to reuse the border and collapsed width. Keep **Cover Safari’s vertical tabs** on and the sidebar on the left. With Accessibility access, the app measures Safari’s strip and uses it as the minimum width.

Settings and setup follow your Mac’s light or dark appearance with a solid background. Choose glass or a solid color for the sidebar itself. Three seconds after the sidebar hides, the app releases its views and clears cached site icons from memory.

### Open a new tab in Safari’s address bar

Choose **Settings → General → When clicking New Tab → Address bar · Safari**. With history enabled, click **+** to open a Safari tab and focus the address bar. Safari supplies recent visits and suggestions for the current profile. This uses Accessibility and requires no history file.

Right-click **+** or **New tab** and turn off **Show history in New Tab** for Google-only search in the app’s field. This leaves browser history recording unchanged.

The examples below show the optional **Address bar · Safari Sidebar** field. It opens near the browser toolbar and also serves as a fallback when Safari’s New Tab command is unavailable. Press **Tab** or **→** to accept a completion.

| History on by default | History off |
| --- | --- |
| <img src="docs/screenshots/search.png" alt="New Tab matching the National Weather Service from history and suggesting weather searches" width="480"> | <img src="docs/screenshots/google.png" alt="New Tab showing only Google search suggestions in dark mode" width="480"> |
| Recent choices, saved sites, open tabs and suggestions from your selected engine. | Google search and suggestions in your Mac’s language and region. Typed addresses still open directly. |

- **Click the clock inside the app’s search field** to switch modes. The setting persists between launches. The clock beside New tab in the sidebar reopens closed tabs.
- With **Address bar · Safari Sidebar** selected, open **General → Safari history → Connect** and choose **History.db** to include visited pages. Access is optional and read-only. Without a connection, recent choices come from this app session.
- **Turn off Search suggestions** to stop online completions in the app’s field. Safari’s own search settings govern the native field.
- **Find settings faster.** The app jumps to the matching control. A scrollable space switcher keeps icons readable, and favorites leave room for tabs in shorter windows.
- **Protect saved work.** The app checks that a tab closed before marking it suspended. Backup entries show their source, and failed library writes offer retry and export.

See the [changelog](CHANGELOG.md) for details.

## Organize Safari tabs

| What you want to do | How to do it |
| --- | --- |
| Save a project | Create a space, choose an icon, then use **⌥⌘S** to save the current page or **⌥⌘T** to save all tabs. |
| Bring your bookmarks | Connect Safari favorites for read-only access or import Chrome bookmarks and Arc spaces in General. |
| Keep fewer tabs open | Choose **Close copies** for duplicates. Command-click or Shift-click to select several tabs to save, move or close together. |
| Keep a heavy ChatGPT tab open | Set **Light Memory → Saving strength** to **High**, set **Suspend unused tabs after** to **Never** and check any site or folder overrides. Background cleanup requires JavaScript from Apple Events. |
| Suspend idle tabs | Right-click a folder or space and set a suspension delay or **Never**. Save edits first. A suspended page closes and reloads when reopened. |
| Customize the sidebar | Pick one of 24 themes, mix colors and fonts, or choose day and night themes. Preview changes before saving. |

<img src="docs/screenshots/spaces.jpg" alt="Work, Personal and Study spaces showing different tabs and color themes" width="100%">

[Read the vertical tabs setup guide](https://anglersondev.github.io/safari-sidebar/safari-vertical-tabs-mac.html) · [See folder settings](docs/screenshots/folders.png) · [See Light Memory settings](docs/screenshots/light-memory.png)

<details>
<summary><strong>Screenshot gallery</strong> · Favorites, tabs, suspension, themes and settings</summary>

### Safari favorites and folders

<img src="docs/screenshots/favorites.jpg" alt="Safari bookmarks displayed as sections with custom colors and folder icons" width="100%">

### Duplicate tabs and multiple selection

<img src="docs/screenshots/tab-cleanup.jpg" alt="Controls for closing repeated tabs and selecting several tabs together" width="100%">

### Tab suspension by space and folder

<img src="docs/screenshots/suspend.jpg" alt="Separate idle timers for spaces and their folders" width="100%">

### Themes and list styles

<img src="docs/screenshots/themes.jpg" alt="Twelve examples from the built-in theme collection" width="100%">
<img src="docs/screenshots/styles.jpg" alt="Classic, Clean, Colorful and Projects list styles" width="100%">

### Live appearance preview

<img src="docs/screenshots/appearance.png" alt="Appearance preferences beside a live sidebar preview" width="100%">

### Search settings

<img src="docs/screenshots/settings.png" alt="General preferences for Safari’s address bar and New Tab history" width="85%">

Screenshots use example tabs and sample measurements.

</details>

## Keyboard shortcuts

| Action | Shortcut |
|---|---|
| Show or collapse the sidebar | <kbd>⌥</kbd> <kbd>⌘</kbd> <kbd>B</kbd> |
| Search tabs and sites | <kbd>⌥</kbd> <kbd>⌘</kbd> <kbd>K</kbd> |
| Save the current tab | <kbd>⌥</kbd> <kbd>⌘</kbd> <kbd>S</kbd> |
| Save all tabs | <kbd>⌥</kbd> <kbd>⌘</kbd> <kbd>T</kbd> |
| Reopen the last closed tab | <kbd>⇧</kbd> <kbd>⌥</kbd> <kbd>⌘</kbd> <kbd>T</kbd> |
| Copy the current link | <kbd>⇧</kbd> <kbd>⌥</kbd> <kbd>⌘</kbd> <kbd>C</kbd> |
| Light Memory for this tab | <kbd>⌃</kbd> <kbd>⌥</kbd> <kbd>R</kbd> |
| Suspend this tab now | <kbd>⌃</kbd> <kbd>⌥</kbd> <kbd>S</kbd> |
| Go to a space | <kbd>⌃</kbd> <kbd>1</kbd> to <kbd>9</kbd> |

You can change these keys in **Settings > Shortcuts**, except the ones for spaces.

<img src="docs/screenshots/shortcuts.png" alt="Safari Sidebar settings with customizable keyboard shortcuts for Safari tabs" width="70%">

## Supported browsers

Safari is the main focus and gets the most testing. The sidebar can also list tabs from Safari Technology Preview, Google Chrome, Brave, Microsoft Edge, Vivaldi and Arc.

## Backup and restore

Enable **Settings → General → Sync with iCloud**. While Safari Sidebar runs, changes to spaces, folders, saved sites and individual folder colors sync automatically. Wait for **Saved to iCloud** to confirm the upload. Layout choices such as Compact and Show All stay on each Mac.

The library is stored in **~/Library/Application Support/Safari Sidebar**. Daily copies and snapshots before deletions live in **Backups**. With optional iCloud sync on, look in **iCloud Drive → Safari Sidebar → Backups** for cloud copies.

1. Open **Settings → General → Backup copy → Restore**.
2. Choose a date marked **Mac** or **iCloud**. Restoring replaces the current library.
3. Check your spaces and saved sites. Use **Undo restore** to return to the previous library.

Sync carries edits and deletions between Macs. For a separate archive, use **Settings → General → Library → Export**. New cloud copies exclude suspended tabs, last-opened dates, scroll positions and media positions. They do not back up your full Safari profile.

## Privacy

- The app has no account, ad tracking or usage analytics. It requests site icons from websites and can check GitHub daily for updates. Disable update checks under **Settings → About**.
- The app’s optional field keeps up to 50 recent choices in memory. **Clear the list** removes those choices. Connected Safari history stays on your Mac. Disconnecting leaves Safari’s own history intact.
- In that field, with online suggestions enabled, eligible text goes to your selected search engine, or Google when history is off. The helper uses an ephemeral session without cookies. Recognized URLs are excluded from suggestion requests.
- Searches opened in your browser follow that browser’s cookies, account and history settings. Use a private browser window when you need private browsing.

## FAQ

### How do I see which saved sites are open in Safari?

Click ••• next to Work or one of its folders and choose Open sites in this space. Line adds a small stroke beside the icon, Dot uses a dot and No marker hides both. Choose Marker color for a different accent. Favorites keep their own appearance.

### What is Safari Sidebar?

Safari Sidebar is a free, native Mac app that puts vertical tabs, saved sites, folders and spaces beside Safari. It runs on macOS 14 or later on Apple silicon and Intel Macs and supports 35 languages.

### How do I get vertical tabs in Safari on Mac?

Install Safari Sidebar, open Safari and allow Automation during setup. The app lists your open tabs beside the browser window. Use Option–Command–B to show or collapse the sidebar.

### Is Safari Sidebar a Safari extension?

It runs as a separate Swift app. You keep using Safari, its window and your existing profiles. Spaces organize tabs inside the sidebar and share your browser’s cookies.

### Can I organize Safari tabs like Arc spaces?

Create a space for each project and give it a name, icon and color. Move tabs between spaces, save related sites in folders and keep shared favorites at the top. Each space can have its own theme.

### How can I open a saved site in a new Safari tab every time?

In Settings → Folders → When clicking a site in a space, select Always open a new tab. Each click creates a regular tab below New tab. The saved site stays in its folder as a shortcut. This setting applies across spaces and leaves Favorites unchanged.

### How do I hide the Work icon and folders in the collapsed sidebar?

In Settings → Sidebar, choose Collapse to icons. Expand the sidebar and open Work → ••• → Space in the collapsed sidebar. Choose Space icon (default), Folders or Hide. This applies to all spaces. Hide leaves Favorites and tabs visible and keeps all saved sites. To bring the icons back, use ••• beside Work or any folder in the expanded sidebar, or right-click + in the collapsed sidebar.

### How do I expand Safari bookmark folders in the sidebar?

Open Settings → Folders and select List for Favorites. Click any folder to expand it below the title. Its subfolders also expand in place. The Space layout control works independently for saved sites.

### How do I keep open tabs visible below long folders?

Set Favorites height and Space height to Compact to scroll inside each section. Choose Show All to scroll through expanded folders and open tabs together.

### Can I color only the folder header?

Yes. In Settings → Folders → Apply folder color to, select Folder only. Icons adds a thin color guide and matching icon backgrounds. Background tints the sites inside each folder. Suspended sites keep full text contrast.

### Can I set a different background for each folder?

Right-click a folder and choose Color and icon. Folder color controls the header. Background color applies to the sites inside. Choose No background for neutral rows or Default to inherit the shared setting. These choices are stored in the app’s library.

### How do I hide the recently closed tabs list?

Right-click New tab or + and turn off Show closed tabs, or use Settings → General. This hides the clock and Reopen closed tab menu. Shift–Option–Command–T still works. Your search history preference stays the same.

### Can I keep only the tab icons visible in Safari?

In Settings → Sidebar, choose Collapse to icons. Hover over the icons to expand the panel. Move away and it returns to icons after 0.15, 0.35 or 1 second. Choose Always open to keep the titles visible.

### How do I resize the Safari sidebar?

Choose Compact, Normal or Large in Settings → Sidebar for the open panel. Use Appearance → Sidebar for the icon strip, border thickness and color. The sliders cover 220–380 pt open and 44–92 pt collapsed. With Cover Safari’s vertical tabs enabled on the left, Safari’s own strip sets the minimum width.

### How do I use Safari history in New Tab?

Select Address bar · Safari under Settings → General and enable Show history in New Tab. Click + to open a tab and focus Safari’s own address bar. Safari decides which recent visits and suggestions appear for your profile. This mode uses Accessibility and requires no history file.

### How do I turn off history and keep Google suggestions?

Right-click New tab or + and turn off Show history in New Tab. Safari Sidebar opens its own field near the toolbar with Google search and optional suggestions in your Mac’s language and region. Local matches are hidden. Browser history recording stays unchanged.

### How do I disable online autocomplete?

Turn off Search suggestions in Settings → General for the app’s field. For Safari’s address bar, use Safari’s own search settings. Submitting a query still opens your search engine.

### How do I reopen a closed tab or close duplicates?

Use Shift–Option–Command–T to reopen the last closed tab. The clock beside New tab lists recent closures. Close copies keeps one tab for each address and prefers the active copy.

### How can I reduce background activity without closing ChatGPT?

In Settings → Light Memory, enable Save memory without closing anything and select High. Choose Never for suspension and check any tab, site or folder rules. With JavaScript from Apple Events enabled, the app slows new short timers and skips rendering hidden ChatGPT panels where supported. It keeps the network connection open and defers cleanup when it detects an active response, draft or attachment. Safari controls how much memory the page retains.

### Can Safari Sidebar reduce memory use?

Suspending a tab closes it in the browser and keeps a link in the sidebar. Opening it again reloads the page. Automatic suspension skips a page when it cannot check for activity. Manual suspension asks for confirmation in that case. Save edits first.

### Can I set suspension times by folder?

Right-click a space or folder and choose a delay or Never. The space rule applies to sites saved directly in it. A folder rule applies to its own saved sites. A specific tab or website rule takes priority.

### Can I import bookmarks?

You can connect Safari favorites for read-only access. Settings → General also supports importing Chrome bookmarks and Arc spaces and folders.

### What does iCloud sync include?

Optional iCloud Drive sync shares spaces, folders, favorites, saved sites and each folder’s color and background across Macs. Layout preferences stay on the Mac. New cloud copies omit suspended tabs, last-opened dates, scroll positions and media positions. The New Tab history list stays in memory.

### How do automatic iCloud backups work?

Turn on Sync with iCloud in Settings → General. While the app runs, it syncs library changes and keeps a dated copy each day, plus snapshots before deletions. Look for Saved to iCloud to confirm the upload. The Mac keeps local backups too.

### How do I restore a Safari Sidebar backup?

In Settings → General → Backup copy, select Restore and pick a date marked Mac or iCloud. Undo restore brings back the previous library. The app keeps ten recent daily copies, then up to eight weekly and twelve monthly copies, plus up to fifteen snapshots before deletions.

### Which browsers does it support?

Safari is the primary browser. The app can also list tabs from Safari Technology Preview, Chrome, Brave, Microsoft Edge, Vivaldi and Arc. Browser-specific capabilities vary.

### What network connections does the app make?

The app requests icons from websites, checks GitHub for updates if enabled, and sends eligible typed queries to the search engine when suggestions are enabled. Suggestion requests use an ephemeral session without cookies. Optional sync uses your iCloud Drive. The app has no analytics or account.

### Is Safari Sidebar free?

Yes. The Mac installer and source code are on GitHub. Donations are optional.

### Why does macOS show a warning?

The installer is not notarized by Apple. Download from the official GitHub release and check the file digest before opening. If you trust the download, look for Open Anyway in System Settings → Privacy & Security.

## Build from source

Install Apple’s Command Line Tools and Python 3. Run these commands on macOS.

```bash
git clone https://github.com/Anglersondev/safari-sidebar.git
cd safari-sidebar
./build.sh        # creates "build/Safari Sidebar.app"
swift test        # runs the tests
python3 idiomas/conferir.py
scripts/conferir-telas.sh  # renders 164 example screens in an isolated profile
./empacotar.sh    # creates the .dmg installer
```

## Contributing

Experienced Swift and macOS developers are very welcome. You can help by fixing bugs, testing on different Macs and macOS versions, reviewing code or improving translations.

Start with the [contributing guide](CONTRIBUTING.md), then pick an [open issue](https://github.com/Anglersondev/safari-sidebar/issues) or open a new one with your idea.

## Help and feedback

Found a problem or have an idea? [Open an issue](https://github.com/Anglersondev/safari-sidebar/issues).

## Credits and support

Created and maintained by [**Anglerson**](https://anglerson.com.br). [**OpenAI Codex**](https://openai.com/codex/) contributed to the 1.1.2 implementation, regression tests and documentation.

If Safari Sidebar helps you, [buy me a coffee](https://pixgg.com/Anglerson) to keep the project active. Starring the repository also helps other people find it.

---

<sub>Safari Sidebar is an independent project. It is not affiliated with, endorsed by or sponsored by Apple Inc. Safari, Mac and macOS are trademarks of Apple Inc. Other names belong to their owners.</sub>
