# PDFViewer

Visor de documentos PDF para [NEXTSPACE](https://github.com/trunkmaster/nextspace),
construido sobre GNUstep y Poppler.

> 🌐 [English version](README.md)

---

## Características

- Apertura y visualización de documentos PDF multipágina
- Dos modos de visualización:
  - **Single Page** — una página centrada con scroll horizontal y vertical
  - **Continuous** — todas las páginas en scroll continuo vertical
- Navegación por botones, campo de página y atajos de teclado
- Zoom con niveles predefinidos (50 % – 250 %)
- Panel lateral de miniaturas colapsable
- Búsqueda de texto con resaltado y navegación entre resultados (panel Find)
- Panel de información del documento (metadatos PDF)
- Panel de fuentes del documento (Fonts Info) — muestra fuentes embebidas, tipo y sustitución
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
| Cairo | 1.14 |
| clang | cualquier versión con soporte C99 |

---

## Instalación de dependencias

### Debian / Ubuntu

```bash
sudo apt-get update
sudo apt-get install \
    libpoppler-glib-dev \
    libcairo2-dev \
    libglib2.0-dev
```

### Fedora / RHEL / CentOS Stream

```bash
sudo dnf install \
    poppler-glib-devel \
    cairo-devel \
    glib2-devel
```

> GNUstep debe instalarse por separado siguiendo la
> [guía de compilación de NEXTSPACE](https://github.com/trunkmaster/nextspace).

---

## Compilación

Cargar el entorno GNUstep y compilar:

```bash
. /Developer/Makefiles/GNUstep.sh
make
```

Limpiar:

```bash
make clean
```

Instalar en el entorno GNUstep:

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
│   ├── PDFDocument.h/m           — wrapper PopplerDocument; metadatos, fuentes
│   ├── PDFPage.h/m               — wrapper PopplerPage; renderizado y búsqueda
│   ├── PDFPageCache.h/m          — caché de imágenes renderizadas (NSCache)
├── Views/
│   ├── PDFPageView.h/m           — vista de una página con selección de texto
│   ├── PDFContinuousView.h/m     — vista de páginas continuas
│   ├── ThumbnailView.h/m         — panel lateral de miniaturas
│   ├── PDFViewerZoom.h           — constantes de nivel de zoom (compartidas)
├── Panels/
│   ├── FindPanel.h/m             — panel flotante de búsqueda (construido en código)
│   ├── InfoPanel.h/m             — panel de metadatos (cargado desde .gorm)
│   ├── FontsInfoPanel.h/m        — panel de fuentes (construido en código)
│   ├── AboutPanel.h/m            — panel Acerca de
│   ├── PreferencesPanel.h/m      — panel de preferencias
├── Resources/
│   ├── PDFViewer.gorm            — menú principal y ventana principal
│   ├── InfoPanel.gorm            — panel de información
│   ├── AboutPanel.gorm           — panel Acerca de
│   ├── Preferences.gorm          — panel de preferencias
│   ├── PrintPanel.gorm           — panel de impresión
│   ├── *.tiff                    — iconos de la barra de herramientas
├── GNUmakefile
├── GNUmakefile.preamble
└── main.m
```

---

## Barra de herramientas

La barra se construye por código en `WindowController._buildUI`:

```
[◀◀] [◀] [▶] [▶▶]   [página] de [total]   Zoom: [popup]   [ℹ] [□] [≡] [🔍]
```

| Botón | Icono | Acción |
|---|---|---|
| First / Prev / Next / Last | FirstPage.tiff … | Navegación |
| Document Info | infoPanel.tiff | `showInfoPanel:` |
| Single Page | siglePage.tiff | `setSinglePageMode:` |
| Continuous | continuousPage.tiff | `setContinuousMode:` |
| Find | searchText.tiff | `performFind:` |

**Atajos de teclado** (con foco en la vista del documento):

| Tecla | Acción |
|---|---|
| ← ↑ / Re Pág | Página anterior |
| → ↓ / Av Pág | Página siguiente |
| Inicio | Primera página |
| Fin | Última página |
| Cmd + | Aumentar zoom |
| Cmd – | Reducir zoom |
| Cmd 0 | Restablecer zoom (100%) |

---

## Panel de impresión

Panel propio cargado desde `Resources/PrintPanel.gorm`.

**Conexiones GORM requeridas** (File's Owner = `PDFViewerDocument`):

| Outlet / Action | Control |
|---|---|
| `_printPanel` | NSPanel |
| `_printerPopup` | NSPopUpButton |
| `_radioMatrix` | NSMatrix (3 radio buttons) |
| `_fromField` | NSTextField "desde" |
| `_toField` | NSTextField "hasta" |
| `confirmPrint:` | Botón Print |
| `cancelPrint:` | Botón Cancel |
| `radioChanged:` | NSMatrix |
| `printerChanged:` | NSPopUpButton |

Tags del NSMatrix: `0` = All pages · `1` = Current page · `2` = Pages from.

La impresora por defecto se obtiene via `lpstat -d` en tiempo de ejecución,
porque GNUstep no refleja correctamente el default de CUPS.

---

## Claves de NSUserDefaults

| Clave | Tipo | Por defecto | Descripción |
|---|---|---|---|
| `PDFViewerDefaultZoom` | Float | `1.0` | Zoom inicial al abrir |
| `PDFPageCacheMaxCostBytes` | Integer | `134217728` (128 MB) | Tamaño máximo de caché |
| `PDFViewerViewMode` | Integer | `0` | Último modo (0=Single, 1=Continuous) |

---

## Licencia

GNU General Public License v2 o posterior.
Copyright © 2026 Andres Morales.
