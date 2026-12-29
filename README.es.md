# PDFViewer

Visor de documentos PDF para [NEXTSPACE](https://github.com/trunkmaster/nextspace),
construido sobre GNUstep y Poppler.

> 🌐 [English version](README.md)

---

## Características

- Apertura y visualización de documentos PDF multipágina
- Apertura por doble clic mediante asociación de tipo de archivo PDF (con icono de documento propio)
- Usa los paneles de archivo de NEXTSPACE (`NXTOpenPanel` / `NXTSavePanel`) para Abrir y Guardar como
- La primera vez, los documentos abren mostrando la página completa (**Fit Page**), con la
  ventana ajustada a la relación de aspecto de la página al ~93 % del alto disponible;
  el zoom, las miniaturas y la posición de la ventana se recuerdan entre sesiones
- Dos modos de visualización:
  - **Single Page** — una página centrada con scroll horizontal y vertical
  - **Continuous** — todas las páginas en scroll continuo vertical
- Navegación por botones, campo de página y atajos de teclado
- Zoom con niveles predefinidos (50 % – 250 %) más **Fit Width** y **Fit Page**
- Panel lateral de miniaturas colapsable (la ventana se ensancha para mostrarlo, sin comprimir el documento)
- Búsqueda de texto con resaltado y navegación entre resultados (panel Find)
- Selección de texto con el ratón; **Copy**, **Enter Selection** (el texto que se busca) y **Jump To Selection**
- **Back** y **Forward** por las páginas visitadas, y **Next Window**
- Documentos protegidos con contraseña
- Panel de información del documento (metadatos PDF)
- Panel de fuentes del documento (Fonts Info) — muestra fuentes embebidas, tipo y sustitución
- Panel de impresión propio con selección de impresora y rango de páginas
- Preferencias — interpretación del 100 %, iniciar en la última página vista, modo de vista inicial
- Interfaz con estilo NEXTSPACE/NeXT (`NSNeXTBezelStyle`)

### Capturas

![Una página con la barra de miniaturas](Screenshots/Pages.png)

![Texto encontrado en el modo continuo](Screenshots/Find.png)

![La información y las fuentes de un documento](Screenshots/Info.png)

El documento que se ve es el manual de [Nettle](https://www.lysator.liu.se/~nisse/nettle/), que es de dominio público.

---

## Requisitos

| Dependencia | Versión mínima |
|---|---|
| GNUstep-base | 1.28 |
| GNUstep-gui | 0.29 |
| NEXTSPACE DesktopKit | provee `NXTOpenPanel` / `NXTSavePanel` |
| Poppler GLib | 0.86 |
| GLib | 2.0 |
| Cairo | 1.14 |
| CUPS | opcional, para imprimir |
| clang | cualquier versión con soporte C99 |

---

## Instalación de dependencias

### Debian / Ubuntu

```bash
sudo apt-get update
sudo apt-get install \
    libpoppler-glib-dev \
    libcairo2-dev \
    libfontconfig-dev \
    libglib2.0-dev
```

### Fedora / RHEL / CentOS Stream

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

Para imprimir hace falta además CUPS. Con `cups-pdf` se añade una impresora que escribe archivos PDF:

```bash
sudo pkg install cups cups-filters
sudo sysrc cupsd_enable=YES
sudo service cupsd start
```

> GNUstep debe instalarse por separado siguiendo la
> [guía de compilación de NEXTSPACE](https://github.com/trunkmaster/nextspace).

---

## Compilación

### GNU/Linux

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

### FreeBSD

Los makefiles necesitan GNU make, que se llama `gmake`; el `make` del sistema no sirve.
Desde la carpeta del código, en `sh`, `bash` o `zsh`:

```bash
. /Developer/Makefiles/GNUstep.sh
gmake distclean
gmake
```

`gmake distclean` solo hace falta la primera vez, o si el código se compiló en otro
sistema.

Probarlo sin instalarlo:

```bash
openapp ./PDFViewer.app
```

Instalarlo en `/Applications`, para todos los usuarios. `sudo` no conserva el entorno de
GNUstep, por eso se carga de nuevo:

```bash
sudo sh -c '. /Developer/Makefiles/GNUstep.sh && gmake install'
```

Quitarlo:

```bash
sudo sh -c '. /Developer/Makefiles/GNUstep.sh && gmake uninstall'
```

Si la compilación se detiene con `'poppler/glib/poppler.h' file not found`, falta el
paquete `poppler-glib`: ver [Instalación de dependencias](#instalación-de-dependencias).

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
│   ├── PDFFontSubstitutes.h/m    — sustitutas de las fuentes que un documento no trae
│   ├── PDFPageCache.h/m          — imágenes de páginas dibujadas, con límite de memoria
├── Views/
│   ├── DocumentScrollView.h/m    — muestra solo las barras que el documento necesita
│   ├── PDFViewerKeys.h/m         — teclas de página y zoom, comunes a las dos vistas
│   ├── PDFViewerMarks.h/m        — marcas sobre las páginas (búsqueda, selección), comunes a las dos vistas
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
│   ├── FontSubstitutesBox.h/m    — sus listas para elegir las sustitutas de fuentes (hechas en código)
├── Screenshots/                  — imágenes de este archivo
├── Resources/
│   ├── PDFViewer.gorm            — menú principal y ventana principal
│   ├── InfoPanel.gorm            — panel de información
│   ├── AboutPanel.gorm           — panel Acerca de
│   ├── Preferences.gorm          — panel de preferencias
│   ├── PrintPanel.gorm           — panel de impresión
│   ├── *.tiff                    — iconos de la aplicación y de sus documentos
├── GNUmakefile
├── GNUmakefile.preamble
├── PDFViewerInfo.plist          — metadatos del bundle + asociación del tipo PDF
└── PDFViewer_main.m
```

---

## Barra de herramientas

La barra está en `Resources/Document.gorm`, donde también están sus iconos:

```
[◀◀] [◀] [▶] [▶▶]   [página] de [total]   Zoom: [popup]   [ℹ] [□] [≡] [🔍]
```

| Botón | Icono | Acción |
|---|---|---|
| First / Prev / Next / Last | FirstPage.tiff … | Navegación |
| Document Info | infoPanel.tiff | `showInfoPanel:` |
| Single Page | singlePage.tiff | `setSinglePageMode:` |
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
porque GNUstep no refleja correctamente el default de CUPS. El trabajo se envía con el
`lp` de CUPS, que está en `/usr/local/bin` en FreeBSD y en `/usr/bin` en GNU/Linux.

---

## Fuentes que no vienen en el documento

Algunos documentos, casi siempre antiguos, nombran sus fuentes pero no las llevan dentro. Si la
original está instalada, se usa. Si no, `PDFFontSubstitutes` tiene una tabla con las más
cercanas a las letras comunes, elegidas comparando el ancho de sus letras: por ejemplo,
Bitstream Charter para Caslon, P052 para Palatino, C059 para Century y Helvetica para Univers.
Las demás quedan en manos de fontconfig. El panel de fuentes muestra cuál se usa. Cada letra
conserva la posición de la fuente original, así que la separación no queda perfecta.

Se pueden elegir otras en el panel de Preferencias, para las fuentes de la tabla y para
cualquier otra; valen para los documentos que se abran desde entonces. También desde la
terminal, con el nombre de la fuente, o una parte, y el de su sustituta, o una lista:

```bash
defaults write PDFViewer PDFViewerFontSubstitutes '{ Caslon = "Charis SIL"; Futura = (Jost, Helvetica); }'
```

---

## Claves de NSUserDefaults

| Clave | Tipo | Por defecto | Descripción |
|---|---|---|---|
| `PDFPageCacheMaxCostBytes` | Integer | `134217728` (128 MB) | Tamaño máximo de caché de imágenes |
| `PDFViewerScaleMode` | Integer | `1` | Interpretación del 100 % (0 = 1 pt : 1 px, 1 = tamaño de impresión) |
| `PDFViewerRestoreLastPage` | Bool | `YES` | Reabrir el documento en la última página vista |
| `PDFViewerFirstTimeViewMode` | Integer | `0` | Modo de vista en la primera apertura (0 = Single Page, 1 = Continuous) |
| `PDFViewerDocumentState` | Dictionary | — | Última página vista de los 200 documentos cerrados más recientemente |
| `PDFViewerWindowOrigin` | String | — | Posición de ventana recordada |
| `PDFViewerThumbnailsVisible` | Bool | `NO` | Si las miniaturas estaban a la vista |
| `PDFViewerSavedZoomMode` | Integer | `101` | Zoom recordado (0 = nivel fijo, 100 = Fit Width, 101 = Fit Page) |
| `PDFViewerSavedZoomLevelIndex` | Integer | `2` | Nivel fijo recordado (0 = 50 % … 2 = 100 % … 8 = 250 %) |
| `PDFViewerFontSubstitutes` | Dictionary | — | Sustitutas propias de las fuentes que no vienen en el documento (ver arriba) |

---

## Licencia

GNU General Public License v2 o posterior. Véase `LICENSE`.
Copyright © 2020-2026 Andres Morales.
