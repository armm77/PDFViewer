# PDFViewer

A PDF document viewer for [NEXTSPACE](https://github.com/trunkmaster/nextspace), built on GNUstep and Poppler.

> 🌐 [Versión en español](README.es.md)

---

## Features

- Open and display multi-page PDF documents
- Two display modes:
  - **Single Page** — one centered page with horizontal and vertical scrolling
  - **Continuous** — all pages in a continuous vertical scroll
- Navigation via toolbar buttons, page number field, and keyboard shortcuts
- Zoom with predefined levels (25% – 400%)
- Collapsible thumbnail sidebar
- Full-text search with result highlighting and next/previous navigation (Find panel)
- Document metadata panel (Info panel)
- Document fonts panel (Fonts Info panel)
- Custom print panel with printer selection and page range
- NEXTSPACE/NeXT visual style (`NSNeXTBezelStyle` throughout)

---

## Requirements

| Dependency | Minimum version |
|---|---|
| GNUstep-base | 1.28 |
| GNUstep-gui | 0.29 |
| Poppler GLib | 0.86 |
| GLib | 2.0 |
| clang | any version with C99 support |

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
│   ├── PDFPageCache.h/m          — LRU cache for rendered page images
├── Views/
│   ├── PDFPageView.h/m           — single-page view with selection support
│   ├── PDFContinuousView.h/m     — continuous-scroll multi-page view
│   ├── ThumbnailView.h/m         — sidebar thumbnail strip
│   ├── PDFViewerZoom.h           — zoom level constants
│   ├── PDFPrintAccessoryView.h/m — accessory view for the print panel
│   ├── PDFPrintView.h/m          — view used during printing
├── Panels/
│   ├── FindPanel.h/m             — floating text-search panel
│   ├── InfoPanel.h/m             — document metadata panel (loaded from .gorm)
│   ├── FontsInfoPanel.h/m        — document fonts panel (built in code)
│   ├── AboutPanel.h/m            — About panel
│   ├── PreferencesPanel.h/m      — Preferences panel
├── Resources/
│   ├── PDFViewer.gorm            — main menu and application window
│   ├── InfoPanel.gorm            — document info panel
│   ├── PrintPanel.gorm           — custom print panel
│   ├── *.tiff                    — toolbar icons
├── GNUmakefile
├── GNUmakefile.preamble
└── main.m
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

---

## Print panel

The application uses its own print panel instead of the standard GNUstep panel. It is loaded from `Resources/PrintPanel.gorm`.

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

The default printer is resolved at runtime via `lpstat -d` rather than `NSPrintInfo`, because GNUstep does not correctly reflect the CUPS default.

---

## Fonts Info panel

`FontsInfoPanel` is built entirely in code (no `.gorm` needed) and uses the Poppler GLib font scanning API:

```objc
PopplerFontInfo  *fi   = poppler_font_info_new(doc);
PopplerFontsIter *iter = NULL;
poppler_font_info_scan(fi, n_pages, &iter);
```

The panel displays three columns — **Font**, **FontType**, and **Used** — and refreshes automatically when the active document changes.

---

## License

GNU General Public License v2 or later.  
Copyright © 2026 Andres Morales.
