# Changelog

## 1.1.2 (December 30, 2026)

### Open sites in a space

- Show a neutral line next to open sites in lists and below icons in a grid. Choose a dot, a custom color or no marker in Settings → Folders or the ••• menu.
- Check open pages once per list using the tabs already available in the app. Switching tabs keeps the marker visible, and closing the last matching tab removes it.
- Keep shortcuts in Always open a new tab mode separate from tab controls.

### Space icon controls

- Keep the **•••** menu visible beside each space and its folders. Choose which icons appear when the sidebar collapses and how saved links open from the same menu.
- Show **Space icon**, **Folders** and **Hide** as illustrated choices in Sidebar and Folders settings. Hide removes the space and folder icons together. Right-click **+** to bring them back.
- Find the option by searching for a space name, “briefcase” or “hide” in Settings. Existing choices are preserved.

### Opening saved links

- Choose how saved sites open across spaces, independently of Favorites. Reuse an open tab by default, always create a regular tab below New tab or navigate in the current tab.
- Keep the same tab list when the sidebar collapses. Show the space icon, show top-level folders or hide the shortcut. Highlight the active group and scroll to the active tab when the strip is long.
- Show suspended regular tabs in the icon strip with a moon badge. In Always open a new tab mode, keep their scroll positions separate from saved shortcuts.

### Memory use in background tabs

- High mode reduces background work on ChatGPT while keeping its network connection and embedded frames intact. It delays new short timers and lets WebKit skip rendering hidden panels on supported versions. The app defers cleanup when it detects a response, draft or attachment.
- Restore page resources as soon as a tab becomes visible. Release references to removed images and videos, and limit how long blocked requests can accumulate on other sites.
- Apply global strength and exception changes to already-open tabs. Retrying cleanup no longer changes a separate suspension timer. Existing suspension preferences stay in effect.
- Add five WebKit regression tests for High mode. An open tab can still retain substantial memory in Safari.

### Folders and Favorites

- Choose List, Icons or Open to the side separately for Favorites and Spaces. List rows expand in place, including nested Safari bookmark folders. Earlier click and hover preferences cannot override List.
- Choose Compact or Show All for each list or icon grid. Compact scrolls within the section, leaving room for open tabs.
- Choose Folder only, Icons or Background for folder colors. Nested folders use their own color without stacking backgrounds. Keep titles at full contrast, including suspended sites, and truncate long names with an ellipsis.
- Set independent folder and background colors under Color and icon. A folder can override the shared setting or inherit it. Save this choice with local and imported folders in the library and iCloud copies.
- Hide the New Tab clock and the Reopen closed tab menu in General or by right-clicking New tab. The keyboard shortcut and search history remain independent.
- Test the interface with 164 screenshots across English, Portuguese, German and Arabic.

### Sidebar layout and Safari integration

- Keep the app’s icons visible when the pointer leaves, even without Safari’s vertical tabs. Choose a return delay of 0.15, 0.35 or 1 second, or keep the sidebar open.
- Add separate size presets and sliders for both layouts. Save the collapsed width, border color and thickness with a theme. Use Safari’s vertical tab width as a minimum when covering it.
- Open a real Safari tab with the native address bar focused when history is on. Add a New Tab button to the icon strip. Anchor the optional app field near the toolbar.
- Use opaque backgrounds in Settings and setup, improve contrast for selected controls and show the live size preview alongside the border settings.
- Unload hidden sidebar views, dispose of the search panel on close and set a 2 MiB target for the favicon cache.
- Verify that macOS permission prompts and translated controls are packaged separately in all 35 languages.
- Isolate the two asynchronous iCloud tests that change the same preference.

### New Tab in the app’s search field

- Show recent choices by default. The clock inside the search bar hides local history, open tabs and saved sites, and switches searches to Google.
- Connect Safari history in General for read-only matches from up to 500 recent visits. New Tab keeps up to 50 session choices in memory.
- Use the Mac’s language and region for Google suggestions. Recognized addresses and multiline text stay out of suggestion requests.

### Sidebar and settings

- Keep space icons readable with horizontal scrolling, a named menu, an active indicator and support for Reduce Motion.
- Make room for open tabs below favorites on short windows. Use a moon for suspended pages.
- Fit all eight settings categories, include updates in search and highlight matching controls. Follow the Mac’s language on first launch.
- Show pending permissions accurately when setup is skipped.

### Tabs and data

- Target one matching tab per saved-site close action. Check the browser before claiming a suspension succeeded and track idle timers separately for duplicate tabs.
- Skip automatic suspension when activity cannot be checked. Manual suspension asks first.
- Preserve suspended tabs when deleting spaces or restoring cloud data. Avoid repeated IDs after import, repair folder cycles, and distinguish URL query strings and fragments.
- Recover a damaged library from a readable backup. Show retry and export actions on failed writes.
- Label Mac and iCloud restore points separately, retry missing daily copies and check upload state. Omit local playback, scroll and last-opened values from new cloud snapshots before deletion.
- Verify the replacement app before swapping installations. Leave the running version alone if it cannot quit.

## 1.1 (December 23, 2026)

### New

- A suspend time for each space and each folder, and a command to suspend the open ones right away.
- Favorites shown as a list or like a space open their folders downwards with one click. "Open to the side" stays one choice away, in the Favorites "…" menu and in Settings.
- A Folders tab in Settings, with the favorites layouts shown as drawings, a live preview, and color, icon and suspend time of each space and folder in one place.
- Two styles for folder symbols: on the folder, or alone as a thin line icon. The symbol picker now shows thin icons in the chosen color.
- A search box in Settings, and "Reset everything", which keeps your sites, folders, icons and colors.
- The current space at the bottom is no longer boxed: the other spaces are dimmed instead.
- "Copy to space" copies a favorite or a favorites folder into the space and leaves your favorites as they are.
- When the space is hidden, a "Show the space" button stays in the sidebar.
- Favorites shown like a space, and a choice to show favorites, the space or both.
- Folder colors on the whole row, always or only on hover.
- "Back to default" for every color: spaces, folders and each color in Settings. The default for a space is no color.
- The current tab is marked in a neutral tone, with a "Show color on the current tab" switch.
- One "…" button on space, folder and favorites rows, and less used appearance settings under "More options".
- Twelve more themes, including gradient backgrounds, and your own saved themes.
- Four list styles, with colored icon backgrounds, folder lines, uppercase titles, selection shapes, corner shapes and favorites per row.
- A backup before anything is deleted, plus weekly and monthly copies.
- Reopen closed tabs, from a list or with ⇧⌥⌘T.
- Notice when the same page is open twice, with one click to close the copies.
- Pick several tabs (⌘-click or ⇧-click) to save, move or close them together.
- A theme for a single space, and a light theme by day with a dark one at night.
- Change the main keyboard shortcuts in Settings.
- Import bookmarks and folders from Chrome, and spaces from Arc.
- A notice when a new version is out. The app asks GitHub for the latest version once a day and sends nothing about you. You can turn it off in Settings > About.

### Better

- The sidebar steps aside while you move the browser window and comes back when you let go, so it no longer trembles. You can turn this off in Settings > Sidebar.
- Less work in the background: the app checks less often when nothing changes, when another app is in front and when the battery is low.
- The current tab and the current space use the color of the space, and a small dot marks saved sites that are open.
- Long names fade out at the end, and tabs slide in and out.
- Cleaner Settings, without repeated labels.
- No more colored squares behind emoji icons, unless you use the style with icon backgrounds.
- With "Open below" chosen, folders no longer pop up to the side on hover.

## 1.0 (December 22, 2026)

First version.
