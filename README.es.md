# PDFViewer

Visor de documentos PDF para [NEXTSPACE](https://github.com/trunkmaster/nextspace), construido sobre GNUstep y Poppler.

---

## Características

- Apertura y visualización de documentos PDF multipágina
- Dos modos de visualización:
  - **Single Page** — una página centrada con scroll horizontal y vertical
  - **Continuous** — todas las páginas en scroll continuo vertical
- Navegación por botones, campo de página y teclado
- Zoom con niveles predefinidos (25 % – 400 %)
- Panel lateral de miniaturas (thumbnails)
- Búsqueda de texto con resaltado y navegación entre resultados (panel Find)
- Panel de información del documento (metadatos PDF)
- Panel de fuentes del documento (Fonts Info)
- Panel de impresión propio con selección de impresora y rango de páginas
- Interfaz con estilo NEXTSPACE/NeXT (`NSNeXTBezelStyle`)

---

## Requisitos

| Dependencia | Versión mínima |
|---|---|
| GNUstep-base | 1.28 |
| GNUstep-gui | 0.29 |
| Poppler GLib | 0.86 |
| GLib | 2.0 |
| clang | cualquier versión con soporte C99 |

---

## Compilación

```bash
. /Developer/Makefiles/GNUstep.sh
make
```

Para limpiar:

```bash
make clean
```

Para instalar en el entorno GNUstep:

```bash
make install
```

---

## Estructura del proyecto

```
PDFViewer/
├── Application/
│   ├── PDFViewerController.h/m   — NSDocumentController; acciones de menú globales
├── Document/
│   ├── PDFViewerDocument.h/m     — NSDocument; carga PDF, panel de impresión
│   ├── WindowController.h/m      — NSWindowController; barra de navegación, vistas
├── PDF/
│   ├── PDFDocument.h/m           — wrapper sobre PopplerDocument
│   ├── PDFPage.h/m               — wrapper sobre PopplerPage; renderizado y búsqueda
│   ├── PDFPageCache.h/m          — caché LRU de imágenes renderizadas
├── Views/
│   ├── PDFPageView.h/m           — vista de una página (Single Page mode)
│   ├── PDFContinuousView.h/m     — vista de páginas continuas
│   ├── ThumbnailView.h/m         — panel lateral de miniaturas
│   ├── PDFViewerZoom.h           — constantes de nivel de zoom
│   ├── PDFPrintAccessoryView.h/m — vista accesoria del panel de impresión
│   ├── PDFPrintView.h/m          — vista para renderizado de impresión
├── Panels/
│   ├── FindPanel.h/m             — panel flotante de búsqueda de texto
│   ├── InfoPanel.h/m             — panel de metadatos del documento
│   ├── FontsInfoPanel.h/m        — panel de fuentes utilizadas en el documento
│   ├── AboutPanel.h/m            — panel Acerca de
│   ├── PreferencesPanel.h/m      — panel de preferencias
├── Resources/
│   ├── PDFViewer.gorm            — menú principal y ventana principal
│   ├── InfoPanel.gorm            — panel de información del documento
│   ├── PrintPanel.gorm           — panel de impresión
│   ├── *.tiff                    — iconos de la barra de herramientas
├── GNUmakefile
└── main.m
```

---

## Panel de impresión

El panel de impresión es propio de la aplicación (no usa el panel estándar de GNUstep). Se carga desde `Resources/PrintPanel.gorm`.

**Conexiones GORM requeridas** (File's Owner = `PDFViewerDocument`):

| Outlet / Action | Control |
|---|---|
| `_printPanel` | NSPanel |
| `_printerPopup` | NSPopUpButton |
| `_radioMatrix` | NSMatrix (radio buttons) |
| `_fromField` | NSTextField "from" |
| `_toField` | NSTextField "to" |
| `confirmPrint:` | Botón Print |
| `cancelPrint:` | Botón Cancel |
| `radioChanged:` | NSMatrix |
| `printerChanged:` | NSPopUpButton |

Tags del NSMatrix: 0 = All pages · 1 = Current page · 2 = Pages from.

---

## Barra de herramientas

La barra se construye por código en `WindowController._buildUI`. Controles de izquierda a derecha:

`[◀◀] [◀] [▶] [▶▶]  [página] of [total]  Zoom: [popup]  [ℹ] [□] [≡] [🔍]`

| Botón | Icono | Acción |
|---|---|---|
| First / Prev / Next / Last | FirstPage.tiff … | Navegación |
| Info | infoPanel.tiff | `showInfoPanel:` |
| Single Page | siglePage.tiff | `setSinglePageMode:` |
| Continuous | continuousPage.tiff | `setContinuousMode:` |
| Find | searchText.tiff | `performFind:` |

---

## Licencia

GNU General Public License v2 o posterior.  
Copyright © 2026 Andres Morales.
