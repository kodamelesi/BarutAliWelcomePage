# BarutAli Welcome Page — favorite projects and live git status for the RAD Studio 13 Welcome Page

[Türkçe](README.tr.md)

BarutAli Welcome Page adds two panels to the RAD Studio 13 Welcome Page. The
panels are built with the official `ToolsAPI.WelcomePage` API and the IDE's own
list view (`CreateListViewFrame`), so they follow the IDE theme and background.
Each row gets colored, anti-aliased (GDI+) badges underneath.

| Panel | Shows | Double-click | Button on the right |
|---|---|---|---|
| **My Favorite Projects** | Your project groups/projects, their application icon and live git status | Opens the project | Shows the file in Explorer |
| **Recent Projects** | The IDE's File → Reopen project list (read from the registry) | Opens the project | Shows the file in Explorer |

The user interface is available in **English, Turkish, German, Russian and
Portuguese** and can be switched from the panels at any time.

## Requirements

- RAD Studio / Delphi **13 Florence** (BDS 37.0), Win32 IDE.
- [Git for Windows](https://git-scm.com/download/win) for the git badges
  (optional; everything else works without it). `git.exe` is looked up on
  `PATH` and in `%ProgramFiles%\Git\cmd`.

## Installation

1. Open `BarutAliWelcomePage.dpk` in RAD Studio.
2. In the Project Manager, right-click the package → **Install**.
3. Open the Welcome Page (View → Welcome Page). If the panels are not visible,
   click **Edit Layout** (top right) and drag them from "Available Plugins" to
   where you want them. The IDE remembers the layout.

To uninstall: Component → Install Packages → select *BarutAli Welcome Page* →
**Remove**. Settings are kept in `%APPDATA%\BarutAli\WelcomePage`; delete that
folder to remove them too.

## My Favorite Projects

Projects are managed from the panel itself; changes are written to
`config.json` and the panels refresh automatically.

- **Add project…** (last row): adds the project group or the active project
  that is open in the IDE with one click, or lets you pick a `.groupproj`,
  `.dproj` or `.dpk` file. You are asked for the display name; a project that is
  already in the list is not added twice.
- **Right-click a project:** Open, Show in Explorer, Rename, Choose icon /
  Revert to default (exe) icon, Move up / down, Remove from list (project files
  are never touched), plus git commands.

Every edit verifies the target entry's path first. If `config.json` was changed
by hand and the panel was not refreshed yet, the wrong entry is never modified:
a warning is shown, the panels refresh, and you can simply try again.

### Search

A search box above the list filters the projects as you type. It matches the
project name, the path and the current git branch, ignoring case; several
words must all match, in any order (e.g. `erp dev`). **Esc** clears the search,
**↓** moves to the list. The *Add project…* row always stays visible, and git
status keeps updating for all projects while a filter is active.

### Project icons

If no icon is set, all `Icon_MainIcon` entries in the `.dproj` are tried in
order: `$(ProjectName)` is expanded, values with other macros are skipped, and
the path is resolved relative to the `.dproj` folder and then up to three
parent folders (for paths written relative to the repository root). For project
groups the member projects are checked. If nothing is found, a generic icon is
used.

### Git status

| Badge | Meaning | Click |
|---|---|---|
| blue, branch glyph | Current branch | Last 10 commits |
| green `✓ clean` | No changes | — |
| green `+N staged` | Files staged for commit | Changed files |
| amber `~N modified` | Files modified in the working tree | Changed files |
| gray `?N new` | Untracked files | Changed files |
| red `!N conflicts` | Merge conflicts | Changed files |
| blue `↑N` | Commits waiting to be pushed | Those commits |
| purple `↓N` | Commits waiting to be pulled | Those commits |
| red `fetch error` | The last automatic fetch failed | Error text |
| dimmed text | Time and message of the last commit | Last 10 commits |

- **Changed files menu:** Delphi files (`.pas`, `.dfm`, `.dproj`, …) open in the
  IDE; other files are shown in Explorer.
- **Commit menus:** clicking a commit copies its short hash to the clipboard.
- Every git menu ends with **Fetch now**, **Refresh git status** and **Open
  repository folder**.

**When is it refreshed?**

- **Instantly:** repository folders are watched with Windows change
  notifications (no polling). Switching branches, committing, staging, saving a
  file or running git from another tool shows up after 1.5 s of quiet.
- **Periodic fetch:** 20 s after the IDE starts and then every
  `autoFetchMinutes` minutes a background `git fetch` keeps the `↓` count up to
  date. Fetch never opens a password or prompt window; if no credentials are
  stored it fails quietly and shows the `fetch error` badge.
- Git runs in a single background queue and never blocks the IDE (8 s timeout
  for status, 60 s for fetch). Git and its child processes are stopped when the
  package is unloaded.

The badges are drawn through a hook on the IDE's list control. If a future IDE
version changes that control, the panels fall back to plain text.

## Recent Projects

Reads the IDE's **File → Reopen → Projects** list straight from the registry
(`\Closed Projects` under `IOTAServices.GetBaseRegistryKey`); it keeps no
settings of its own. The list is re-read every time the panel is shown.

- **Double-click / right-click → Open** opens the project; the folder button
  shows the file in Explorer.
- **Right-click a row:** Open, Show in Explorer, **Add to favorites…**,
  **Remove this project from the list** (removes only that entry).
- **Clear list…** (last row) empties the whole recent projects list after a
  confirmation.
- Missing files get a red `not found` badge; the others show their extension
  (`DPROJ`, `GROUPPROJ`, `DPK`, …).

> **Note:** clearing/removing changes the registry immediately and the panel
> refreshes at once. The IDE's own **File → Reopen** menu keeps its list in
> memory, so it is fully updated only after an IDE restart; in some cases the
> IDE may write its in-memory list back to the registry when it closes.

## Language

**To change the language,** right-click any row or the empty area of either
panel → **Language** and pick *Automatic (Windows language)*, Türkçe, English,
Deutsch, Русский or Português. The choice is applied immediately and saved to
`config.json`; no IDE restart is needed. When the active language is not
English the menu is titled e.g. "Dil / Language", so it can always be found.

- With `"auto"` (the default) the Windows display language is used; if it is
  not one of the five supported languages, English is used. An unknown code in
  `config.json` (e.g. `"fr"`) also falls back to English.
- Counted texts use the correct singular/plural form (`1 day ago` /
  `2 days ago`; Russian plural rules are respected).
- If a translation is missing, the English text is shown.

## Settings file

`%APPDATA%\BarutAli\WelcomePage\config.json` is created with sample content on
first use. Changes made by hand are picked up on the next edit from the panel
or after an IDE restart. If the file cannot be read, the panel shows a
**Could not read the settings file** row; clicking it opens the file in the IDE.

Before the first edit from the panel a one-time `config.json.bak` backup is
made. When the panel rewrites the file, `//` comment lines are lost; all other
keys and paths with environment variables such as `%APPDATA%` are kept as they
are.

```jsonc
{
  "projects": [
    { "name": "ERP", "path": "D:\\Projects\\ERP\\ERP.groupproj" },
    // without "repo" the project file's folder is used (a subfolder is fine)
    { "name": "Reports", "path": "D:\\Projects\\Reports\\Reports.dproj", "repo": "D:\\Projects" },
    // without "icon" the .dproj's Icon_MainIcon (the exe icon) is used
    { "name": "Service", "path": "D:\\Projects\\Service\\Service.dproj", "icon": "Service.ico" }
  ],
  "language": "auto",       // tr, en, de, ru, pt or auto (Windows language)
  "autoFetchMinutes": 15,   // 0 turns automatic fetch off (max. 1440)
  "watchRepos": true        // reflect repository changes immediately
}
```

- Only **My Favorite Projects** uses `config.json`; **Recent Projects** reads
  the IDE's registry list.
- `//` comments at the start of a line are allowed.
- Paths may contain environment variables such as `%USERPROFILE%` or
  `%APPDATA%`, so the file can be shared within a team.

## Notes

- Built only for Delphi 13 (BDS 37.0) as a Win32 design-time package.
- If the Welcome Page service loads after this package, registration is retried
  every 0.5 s for 60 s.
- `*.bpl`, `*.dcu` and `*.res` are build output; do not commit them.

## License

[MIT](LICENSE) © 2026 BarutAli
