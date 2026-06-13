# PDFViewer

A PDF document viewer for [NEXTSPACE](https://github.com/trunkmaster/nextspace), built on GNUstep and Poppler.

> 🌐 [Versión en español](README.es.md)

---

## Features

- Open and display multi-page PDF documents
- Opens via double-click through PDF file-type association (with a custom document icon)
- Uses the NEXTSPACE file panels (`NXTOpenPanel` / `NXTSavePanel`) for Open and Save As
- Documents open showing the whole first page (**Fit Page**), with the window
  auto-sized to the page's aspect ratio at ~93% of the available screen height;
  the window position is remembered between sessions
- Two display modes:
  - **Single Page** — one centered page with horizontal and vertical scrolling
  - **Continuous** — all pages in a continuous vertical scroll
- Navigation via toolbar buttons, page number field, and keyboard shortcuts
- Zoom with predefined levels (50% – 250%) plus **Fit Width** and **Fit Page**
- Collapsible thumbnail sidebar (the window widens to show it, so the document is never squeezed)
- Full-text search with result highlighting and next/previous navigation (Find panel)
- Document metadata panel (Info panel)
- Document fonts panel (Fonts Info panel) — lists embedded fonts, type and substitution
- Custom print panel with printer selection and page range (All / Current / From–To)
- Preferences — 100% scale interpretation, start on the last viewed page, first-time view mode
- NEXTSPACE/NeXT visual style (`NSNeXTBezelStyle` throughout)

---

## Requirements

| Dependency | Minimum version |
|---|---|
| GNUstep-base | 1.28 |
| GNUstep-gui | 0.29 |
| NEXTSPACE DesktopKit | provides `NXTOpenPanel` / `NXTSavePanel` |
| Poppler GLib | 0.86 |
| GLib | 2.0 |
| Cairo | 1.14 |
| clang | any version with C99 support |

---

## Installing dependencies

### Debian / Ubuntu

```bash
sudo apt-get update
sudo apt-get install \
    libpoppler-glib-dev \
    libcairo2-dev \
    libglib2.0-dev
```

### Fedora / RHEL

```bash
sudo dnf install \
    poppler-glib-devel \
    cairo-devel \
    glib2-devel
```

> GNUstep itself must be installed separately following the
> [NEXTSPACE build guide](https://github.com/trunkmaster/nextspace).

---

## Building

Source the GNUstep environment, then build:

```bash
. /Developer/Makefiles/GNUstep.sh
make
```

Clean:

```bash
make clean
```

Install into the GNUstep environment:

```bash
make install
```

---

## Project structure

```
PDFViewer/
├── Application/
│   ├── PDFViewerController.h/m   — NSDocumentController; global menu actions
├── Document/
│   ├── PDFViewerDocument.h/m     — NSDocument; PDF loading, print panel
│   ├── WindowController.h/m      — NSWindowController; toolbar, view management
├── PDF/
│   ├── PDFDocument.h/m           — PopplerDocument wrapper; metadata, font info
│   ├── PDFPage.h/m               — PopplerPage wrapper; rendering and text search
│   ├── PDFPageCache.h/m          — NSCache-backed rendered page image store
├── Views/
│   ├── PDFPageView.h/m           — single-page view with text selection support
│   ├── PDFContinuousView.h/m     — continuous-scroll multi-page view
│   ├── ThumbnailView.h/m         — sidebar thumbnail strip
│   ├── PDFViewerZoom.h           — zoom level constants (shared)
├── Panels/
│   ├── FindPanel.h/m             — floating text-search panel (built in code)
│   ├── InfoPanel.h/m             — document metadata panel (loaded from .gorm)
│   ├── FontsInfoPanel.h/m        — document fonts panel (built in code)
│   ├── AboutPanel.h/m            — About panel
│   ├── PreferencesPanel.h/m      — Preferences panel
├── Resources/
│   ├── PDFViewer.gorm            — main menu and application window
│   ├── InfoPanel.gorm            — document info panel
│   ├── AboutPanel.gorm           — about panel
│   ├── Preferences.gorm          — preferences panel
│   ├── PrintPanel.gorm           — custom print panel
│   ├── *.tiff                    — toolbar icons
├── GNUmakefile
├── GNUmakefile.preamble
├── PDFViewerInfo.plist          — bundle metadata + PDF document-type association
└── PDFViewer_main.m
```

---

## Toolbar

The toolbar is built entirely in code inside `WindowController._buildUI`. Controls left to right:

```
[◀◀] [◀] [▶] [▶▶]   [page] of [total]   Zoom: [popup]   [ℹ] [□] [≡] [🔍]
```

| Button | Icon | Action |
|---|---|---|
| First / Prev / Next / Last | FirstPage.tiff … | Page navigation |
| Document Info | infoPanel.tiff | `showInfoPanel:` |
| Single Page | siglePage.tiff | `setSinglePageMode:` |
| Continuous | continuousPage.tiff | `setContinuousMode:` |
| Find | searchText.tiff | `performFind:` |

**Keyboard shortcuts** (when document view has focus):

| Key | Action |
|---|---|
| ← ↑ / Page Up | Previous page |
| → ↓ / Page Down | Next page |
| Home | First page |
| End | Last page |
| Cmd + | Zoom in |
| Cmd – | Zoom out |
| Cmd 0 | Reset zoom (100%) |

---

## Print panel

The application uses its own print panel instead of the standard GNUstep panel.
Loaded from `Resources/PrintPanel.gorm`.

**Required GORM connections** (File's Owner = `PDFViewerDocument`):

| Outlet / Action | Control |
|---|---|
| `_printPanel` | NSPanel |
| `_printerPopup` | NSPopUpButton |
| `_radioMatrix` | NSMatrix (3 radio buttons) |
| `_fromField` | NSTextField — "from" page |
| `_toField` | NSTextField — "to" page |
| `confirmPrint:` | Print button |
| `cancelPrint:` | Cancel button |
| `radioChanged:` | NSMatrix |
| `printerChanged:` | NSPopUpButton |

NSMatrix tags: `0` = All pages · `1` = Current page · `2` = Pages from.

The default printer is resolved at runtime via `lpstat -d` rather than `NSPrintInfo`,
because GNUstep does not correctly reflect the CUPS default.

---

## Fonts Info panel

`FontsInfoPanel` is built entirely in code (no `.gorm` needed) and uses the Poppler GLib
font scanning API (`poppler_font_info_new` + `poppler_font_info_scan`).
The panel displays three columns — **Font**, **FontType**, and **Used** —
and refreshes automatically when the active document changes.

---

## NSUserDefaults keys

| Key | Type | Default | Description |
|---|---|---|---|
| `PDFPageCacheMaxCostBytes` | Integer | `134217728` (128 MB) | Max rendered-image cache size |
| `PDFViewerScaleMode` | Integer | `1` | How 100% is interpreted (0 = 1 pt : 1 px, 1 = size on printout) |
| `PDFViewerRestoreLastPage` | Bool | `YES` | Reopen documents on the last viewed page |
| `PDFViewerFirstTimeViewMode` | Integer | `0` | View mode for a first-time open (0 = Single Page, 1 = Continuous) |
| `PDFViewerDocumentState` | Dictionary | — | Per-document last viewed page (path → page) |
| `PDFViewerWindowOrigin` | String | — | Remembered window position |

---

## License

GNU General Public License v2 or later.
Copyright © 2026 Andres Morales.
