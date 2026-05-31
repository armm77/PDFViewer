#
# GNUmakefile — PDFViewer Application
#
# Build:        make
# Install:      make install
# Clean:        make clean
#

GNUSTEP_INSTALLATION_DOMAIN = LOCAL

include $(GNUSTEP_MAKEFILES)/common.make

VERSION      = 0.1.0
PACKAGE_NAME = PDFViewer
APP_NAME     = PDFViewer

PDFViewer_APPLICATION_ICON = PDFViewer.App.tiff

PDFViewer_MAIN_MODEL_FILE = PDFViewer.gorm
PDFViewer_PRINCIPAL_CLASS = NSApplication

# ── App metadata ───────────────────────────────────────────────────────────────
PDFViewer_OBJC_FILES = \
    main.m \
    Application/PDFViewerController.m \
    Document/PDFViewerDocument.m \
    Document/WindowController.m \
    Views/PDFPageView.m \
    Views/PDFContinuousView.m \
    Views/PDFPrintView.m \
    Views/PDFPrintAccessoryView.m \
    Views/ThumbnailView.m \
    Panels/InfoPanel.m \
    Panels/FontsInfoPanel.m \
    Panels/AboutPanel.m \
    Panels/FindPanel.m \
    Panels/PreferencesPanel.m \
    PDF/PDFDocument.m \
    PDF/PDFPage.m \
    PDF/PDFPageCache.m

# ── Header search path ────────────────────────────────────────────────────────
PDFViewer_HEADER_FILES_DIR = .

# ── Resource files ─────────────────────────────────────────────────────────────
PDFViewer_RESOURCE_FILES = \
    Resources/PDFViewer.gorm \
    Resources/InfoPanel.gorm \
    Resources/AboutPanel.gorm \
    Resources/Preferences.gorm \
    Resources/PrintPanel.gorm \
    Resources/PDFViewer-Info.plist \
    Resources/FirstPage.tiff \
    Resources/LastPage.tiff \
    Resources/NextPage.tiff \
    Resources/PreviousPage.tiff \
    Resources/infoPanel.tiff \
    Resources/siglePage.tiff \
    Resources/continuousPage.tiff \
    Resources/searchText.tiff \
    Resources/PDFViewer.App.tiff

# ── gnustep-make rules ─────────────────────────────────────────────────────────
include GNUmakefile.preamble
include $(GNUSTEP_MAKEFILES)/application.make
