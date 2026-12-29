# PDFViewer

A PDF document viewer for [NEXTSPACE](https://github.com/trunkmaster/nextspace), built on GNUstep and Poppler.

> 🌐 [Versión en español](README.es.md)

---

## Features

- Open and display multi-page PDF documents
- Opens via double-click through PDF file-type association (with a custom document icon)
- Uses the NEXTSPACE file panels (`NXTOpenPanel` / `NXTSavePanel`) for Open and Save As
- The first time, documents open showing the whole page (**Fit Page**), with the window
  auto-sized to the page's aspect ratio at ~93% of the available screen height;
  the zoom, the thumbnail sidebar and the window position are remembered between sessions
- Two display modes:
  - **Single Page** — one centered page with horizontal and vertical scrolling
  - **Continuous** — all pages in a continuous vertical scroll
- Navigation via toolbar buttons, page number field, and keyboard shortcuts
- Zoom with predefined levels (50% – 250%) plus **Fit Width** and **Fit Page**
- Collapsible thumbnail sidebar (the window widens to show it, so the document is never squeezed)
- Full-text search with result highlighting and next/previous navigation (Find panel)
- Text selection with the mouse; **Copy**, **Enter Selection** (the text to find) and **Jump To Selection**
- **Back** and **Forward** through the pages visited, and **Next Window**
- Password-protected documents
- Document metadata panel (Info panel)
- Document fonts panel (Fonts Info panel) — lists embedded fonts, type and substitution
- Custom print panel with printer selection and page range (All / Current / From–To)
- Preferences — 100% scale interpretation, start on the last viewed page, first-time view mode
- NEXTSPACE/NeXT visual style (`NSNeXTBezelStyle` throughout)

### Screenshots

![A page with the thumbnail sidebar](Screenshots/Pages.png)

![Text found in the continuous mode](Screenshots/Find.png)

![The information and the fonts of a document](Screenshots/Info.png)

The document shown is the manual of [Nettle](https://www.lysator.liu.se/~nisse/nettle/), which is in the public domain.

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
| CUPS | optional, to print |
| clang | any version with C99 support |

---

## Installing dependencies

### Debian / Ubuntu

```bash
sudo apt-get update
sudo apt-get install \
    libpoppler-glib-dev \
    libcairo2-dev \
    libfontconfig-dev \
    libglib2.0-dev
```

### Fedora / RHEL

```bash
sudo dnf install \
    poppler-glib-devel \
    cairo-devel \
    fontconfig-devel \
    glib2-devel
```

### FreeBSD

```bash
sudo pkg install gmake pkgconf poppler-glib cairo fontconfig glib
```

To print, CUPS is needed as well. Add `cups-pdf` for a printer that writes PDF files:

```bash
sudo pkg install cups cups-filters
sudo sysrc cupsd_enable=YES
sudo service cupsd start
```

> GNUstep itself must be installed separately following the
> [NEXTSPACE build guide](https://github.com/trunkmaster/nextspace).

---

## Building

### GNU/Linux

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

### FreeBSD

The makefiles need GNU make, which is called `gmake`; the `make` of the system does
not work. From the folder of the sources, in `sh`, `bash` or `zsh`:

```bash
. /Developer/Makefiles/GNUstep.sh
gmake distclean
gmake
```

`gmake distclean` is only needed the first time, or when the sources were built in
another system.

Try it without installing it:

```bash
openapp ./PDFViewer.app
```

Install it in `/Applications`, for all users. `sudo` does not keep the environment of
GNUstep, so it is loaded again:

```bash
sudo sh -c '. /Developer/Makefiles/GNUstep.sh && gmake install'
```

Remove it:

```bash
sudo sh -c '. /Developer/Makefiles/GNUstep.sh && gmake uninstall'
```

If the build stops with `'poppler/glib/poppler.h' file not found`, the `poppler-glib`
package is missing: see [Installing dependencies](#installing-dependencies).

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
│   ├── PDFFontSubstitutes.h/m    — substitutes of the fonts a document does not embed
│   ├── PDFPageCache.h/m          — rendered page images, with a memory limit
├── Views/
│   ├── DocumentScrollView.h/m    — shows only the scrollers the document needs
│   ├── PDFViewerKeys.h/m         — keys for pages and zoom, shared by both views
│   ├── PDFViewerMarks.h/m        — marks over the pages (search, selection), shared by both views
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
│   ├── FontSubstitutesBox.h/m    — its lists to choose the substitutes of fonts (built in code)
├── Screenshots/                  — images of this file
├── Resources/
│   ├── PDFViewer.gorm            — main menu and application window
│   ├── InfoPanel.gorm            — document info panel
│   ├── AboutPanel.gorm           — about panel
│   ├── Preferences.gorm          — preferences panel
│   ├── PrintPanel.gorm           — custom print panel
│   ├── *.tiff                    — icons of the application and its documents
├── GNUmakefile
├── GNUmakefile.preamble
├── PDFViewerInfo.plist          — bundle metadata + PDF document-type association
└── PDFViewer_main.m
```

---

## Toolbar

The toolbar comes from `Resources/Document.gorm`, where its icons are too. Controls left to right:

```
[◀◀] [◀] [▶] [▶▶]   [page] of [total]   Zoom: [popup]   [ℹ] [□] [≡] [🔍]
```

| Button | Icon | Action |
|---|---|---|
| First / Prev / Next / Last | FirstPage.tiff … | Page navigation |
| Document Info | infoPanel.tiff | `showInfoPanel:` |
| Single Page | singlePage.tiff | `setSinglePageMode:` |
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
because GNUstep does not correctly reflect the CUPS default. The job is sent with the
`lp` of CUPS, which is in `/usr/local/bin` in FreeBSD and in `/usr/bin` in GNU/Linux.

---

## Fonts Info panel

`FontsInfoPanel` is built entirely in code (no `.gorm` needed) and uses the Poppler GLib
font scanning API (`poppler_font_info_new` + `poppler_font_info_scan`).
The panel displays three columns — **Font**, **FontType**, and **Used** —
and refreshes automatically when the active document changes.

---

## Fonts that are not embedded

Some documents, mostly old ones, name their fonts but do not carry them. The original is
used if it is installed. Otherwise `PDFFontSubstitutes` has a table with the nearest
ones for the common typefaces, chosen by comparing the widths of their letters: for example,
Bitstream Charter for Caslon, P052 for Palatino, C059 for Century and Helvetica for Univers.
Any other is left to fontconfig. The panel above shows the one in use. The letters keep the
positions of the original font, so the spacing is not perfect.

Others can be chosen in the Preferences panel, for the fonts of the table and for any other;
they count for the documents opened from then on. Also from the terminal, with the name of the
font, or a part of it, and that of its substitute, or a list of them:

```bash
defaults write PDFViewer PDFViewerFontSubstitutes '{ Caslon = "Charis SIL"; Futura = (Jost, Helvetica); }'
```

---

## NSUserDefaults keys

| Key | Type | Default | Description |
|---|---|---|---|
| `PDFPageCacheMaxCostBytes` | Integer | `134217728` (128 MB) | Max rendered-image cache size |
| `PDFViewerScaleMode` | Integer | `1` | How 100% is interpreted (0 = 1 pt : 1 px, 1 = size on printout) |
| `PDFViewerRestoreLastPage` | Bool | `YES` | Reopen documents on the last viewed page |
| `PDFViewerFirstTimeViewMode` | Integer | `0` | View mode for a first-time open (0 = Single Page, 1 = Continuous) |
| `PDFViewerDocumentState` | Dictionary | — | Last viewed page of the 200 documents closed most recently |
| `PDFViewerWindowOrigin` | String | — | Remembered window position |
| `PDFViewerThumbnailsVisible` | Bool | `NO` | Whether the thumbnail sidebar was visible |
| `PDFViewerSavedZoomMode` | Integer | `101` | Remembered zoom (0 = fixed level, 100 = Fit Width, 101 = Fit Page) |
| `PDFViewerSavedZoomLevelIndex` | Integer | `2` | Remembered fixed level (0 = 50% … 2 = 100% … 8 = 250%) |
| `PDFViewerFontSubstitutes` | Dictionary | — | Your own substitutes for fonts that are not embedded (see above) |

---

## License

GNU General Public License v2 or later. See `LICENSE`.
Copyright © 2020-2026 Andres Morales.
