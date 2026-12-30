<div align="center">

<img src="docs/icon.png" alt="" width="80">

# Safari Sidebar

**Vertical tabs, folders and spaces for Safari on Mac**

[**Download 1.1.2 for macOS**](https://github.com/Anglersondev/safari-sidebar/releases/download/v1.1.2/Safari-Sidebar-Installer.dmg) · [Website](https://anglersondev.github.io/safari-sidebar/) · [Português do Brasil](https://anglersondev.github.io/safari-sidebar/pt-br.html) · [Release notes](https://github.com/Anglersondev/safari-sidebar/releases/tag/v1.1.2)

Free · macOS 14+ · Apple silicon and Intel · 35 languages

<img src="docs/screenshots/hero.jpg" alt="Safari Sidebar with vertical Safari tabs, favorite sites, project folders and the active space in three themes" width="100%">

</div>

Safari Sidebar is a native Swift app that puts a vertical tab manager beside your Safari window. Group research in folders, separate projects into spaces and keep favorite sites visible across spaces. Close a saved tab in Safari and its link stays in the sidebar for later.

[Installation](#install) · [New in 1.1.2](#new-in-112) · [Organize tabs](#organize-safari-tabs) · [Shortcuts](#keyboard-shortcuts) · [Backup and restore](#backup-and-restore) · [Privacy](#privacy) · [FAQ](#faq) · [Build](#build-from-source)

## Install

1. Open the [official GitHub release](https://github.com/Anglersondev/safari-sidebar/releases/latest) and download **Safari-Sidebar-Installer.dmg**.
2. Open the disk image and double-click **Install Safari Sidebar**.
3. Open Safari and follow the setup guide. Allow **Automation** so the app can list and switch tabs. See **Settings → Permissions** if the sidebar stays empty.
4. Press **⌥⌘B** to show or collapse the sidebar. Choose its position and when it appears in **Settings → Sidebar**.

> [!IMPORTANT]
> The installer is not notarized by Apple. Review the source and compare the SHA-256 digest with the release notes. If you trust the download and macOS blocks it, look for **Open Anyway** in **System Settings → Privacy & Security**.

The app runs beside Safari and needs no browser extension. To remove it, choose **Settings → General → Uninstall**. Deleting saved sites and settings is a separate choice.

## New in 1.1.2

Click **New tab** and start typing. Press **Tab** or **→** at the end of the field to accept the gray completion. Use **↑** and **↓** to select a result, then **Return** to open it.

| History on by default | History off |
| --- | --- |
| <img src="docs/screenshots/search.png" alt="New Tab matching the National Weather Service from history and suggesting weather searches" width="480"> | <img src="docs/screenshots/google.png" alt="New Tab showing only Google search suggestions in dark mode" width="480"> |
| Recent choices, saved sites, open tabs and suggestions from your selected engine. | Google search and suggestions in your Mac’s language and region. Typed addresses still open directly. |

- **Click the clock inside the search field** to switch modes. The setting persists between launches. The clock beside New tab in the sidebar reopens closed tabs.
- **Connect Safari history** under **Settings → General** and select Safari’s **History.db** to include visited pages. Access is optional and read-only. Without a connection, recent choices come from this app session.
- **Turn off Search suggestions** to stop sending queries while typing. Hiding history leaves your browser’s privacy mode unchanged.
- **Find settings faster.** The app jumps to the matching control. A scrollable space switcher keeps icons readable, and favorites leave room for tabs in shorter windows.
- **Protect saved work.** The app checks that a tab closed before marking it suspended. Backup entries show their source, and failed library writes offer retry and export.

See the [changelog](CHANGELOG.md) for details.

## Organize Safari tabs

| What you want to do | How to do it |
| --- | --- |
| Save a project | Create a space, choose an icon, then use **⌥⌘S** to save the current page or **⌥⌘T** to save all tabs. |
| Bring your bookmarks | Connect Safari favorites for read-only access or import Chrome bookmarks and Arc spaces in General. |
| Keep fewer tabs open | Choose **Close copies** for duplicates. Command-click or Shift-click to select several tabs to save, move or close together. |
| Reduce memory use | Right-click a folder or space and set a suspension delay or **Never**. Save edits first. A suspended page closes and reloads when reopened. |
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

<img src="docs/screenshots/settings.png" alt="General preferences for New Tab history, Safari history and search suggestions" width="85%">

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

The library is stored in **~/Library/Application Support/Safari Sidebar**. Daily copies and snapshots before deletions live in **Backups**. With optional iCloud sync on, look in **iCloud Drive → Safari Sidebar → Backups** for cloud copies.

1. Open **Settings → General → Backup copy → Restore**.
2. Choose a date marked **Mac** or **iCloud**. Restoring replaces the current library.
3. Check your spaces and saved sites. Use **Undo restore** to return to the previous library.

Sync carries edits and deletions between Macs. For a separate archive, use **Settings → General → Library → Export**. New cloud copies exclude suspended tabs, last-opened dates, scroll positions and media positions. They do not back up your full Safari profile.

## Privacy

- The app has no account, ad tracking or usage analytics. It requests site icons from websites and can check GitHub daily for updates. Disable update checks under **Settings → About**.
- New Tab keeps up to 50 recent choices in memory. **Clear the list** removes those choices. Connected Safari history stays on your Mac. Disconnecting leaves Safari’s own history intact.
- With online suggestions enabled, eligible text goes to your selected search engine, or Google when history is off. The helper uses an ephemeral session without cookies. Recognized URLs are excluded from suggestion requests.
- Searches opened in your browser follow that browser’s cookies, account and history settings. Use a private browser window when you need private browsing.

## FAQ

### What is Safari Sidebar?

Safari Sidebar is a free, native Mac app that puts vertical tabs, saved sites, folders and spaces beside Safari. It runs on macOS 14 or later on Apple silicon and Intel Macs and supports 35 languages.

### How do I get vertical tabs in Safari on Mac?

Install Safari Sidebar, open Safari and allow Automation during setup. The app lists your open tabs beside the browser window. Use Option–Command–B to show or collapse the sidebar.

### Is Safari Sidebar a Safari extension?

It runs as a separate Swift app. You keep using Safari, its window and your existing profiles. Spaces organize tabs inside the sidebar and share your browser’s cookies.

### Can I organize Safari tabs like Arc spaces?

Create a space for each project and give it a name, icon and color. Move tabs between spaces, save related sites in folders and keep shared favorites at the top. Each space can have its own theme.

### How do I use Safari history in New Tab?

New Tab remembers up to 50 recent choices for the current app session. For visited pages, open Settings → General → Safari history → Connect and choose Safari’s History.db. The app reads up to 500 recent visits locally, subject to macOS permissions. Disconnect to stop reading the file.

### How do I turn off history and keep Google suggestions?

Click the clock in the search field or turn off Show history in New Tab under General. History, saved sites and open tabs disappear from that panel. Google supplies suggestions based on the language and region of your Mac when Search suggestions is on. This leaves your browser’s recording of visits unchanged.

### How do I disable online autocomplete?

Turn off Search suggestions in Settings → General. The app stops requesting suggestions as you type. Submitting a search still opens the search engine. You can also type a web address to open it directly.

### How do I reopen a closed tab or close duplicates?

Use Shift–Option–Command–T to reopen the last closed tab. The clock beside New tab lists recent closures. Close copies keeps one tab for each address and prefers the active copy.

### Can Safari Sidebar reduce memory use?

Suspending a tab closes it in the browser and keeps a link in the sidebar. Opening it again reloads the page. Automatic suspension skips a page when it cannot check for activity. Manual suspension asks for confirmation in that case. Save edits first.

### Can I set suspension times by folder?

Right-click a space or folder and choose a delay or Never. The space rule applies to sites saved directly in it. A folder rule applies to its own saved sites. A specific tab or website rule takes priority.

### Can I import bookmarks?

You can connect Safari favorites for read-only access. Settings → General also supports importing Chrome bookmarks and Arc spaces and folders.

### What does iCloud sync include?

Optional iCloud Drive sync shares spaces, folders, favorites and saved sites across Macs. New cloud copies omit suspended tabs, last-opened dates, scroll positions and media positions. The New Tab history list stays in memory.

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
scripts/conferir-telas.sh  # renders 27 example screens in an isolated profile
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
