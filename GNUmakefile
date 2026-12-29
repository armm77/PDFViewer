#
# GNUmakefile — PDFViewer Application
#
# Build:        make
# Install:      make install
# Clean:        make clean
#

GNUSTEP_INSTALLATION_DOMAIN = LOCAL

# Neither sudo nor every terminal has the environment of NEXTSPACE, which says
# where gnustep-make is and has its tools, such as pl2link, in the PATH.
ifeq ($(strip $(GNUSTEP_MAKEFILES)),)
GNUSTEP_MAKEFILES := $(firstword $(wildcard \
  /Developer/Makefiles \
  /usr/NextSpace/System/Library/Makefiles \
  /usr/GNUstep/System/Library/Makefiles \
  /usr/local/share/GNUstep/Makefiles \
  /usr/share/GNUstep/Makefiles))
endif
ifeq ($(strip $(GNUSTEP_MAKEFILES)),)
$(error gnustep-make was not found. Load the environment of GNUstep first)
endif
ifeq ($(shell command -v pl2link 2>/dev/null),)
empty :=
export PATH := $(PATH):$(subst $(empty) $(empty),:,$(wildcard \
  /usr/NextSpace/bin /usr/local/NextSpace/bin /Library/bin))
endif

include $(GNUSTEP_MAKEFILES)/common.make

VERSION      = 0.6.3
PACKAGE_NAME = PDFViewer
APP_NAME     = PDFViewer

PDFViewer_APPLICATION_ICON = PDFViewer.App.tiff
PDFViewer_MAIN_MODEL_FILE = PDFViewer.gorm
PDFViewer_PRINCIPAL_CLASS = NSApplication

# ── App metadata ───────────────────────────────────────────────────────────────
PDFViewer_OBJC_FILES = \
    PDFViewer_main.m \
    Application/PDFViewerController.m \
    Document/PDFViewerDocument.m \
    Document/WindowController.m \
    Views/DocumentScrollView.m \
    Views/PDFViewerKeys.m \
    Views/PDFViewerMarks.m \
    Views/PDFPageView.m \
    Views/PDFContinuousView.m \
    Views/ThumbnailView.m \
    Panels/InfoPanel.m \
    Panels/FontsInfoPanel.m \
    Panels/AboutPanel.m \
    Panels/FindPanel.m \
    Panels/PreferencesPanel.m \
    Panels/FontSubstitutesBox.m \
    PDF/PDFDocument.m \
    PDF/PDFPage.m \
    PDF/PDFFontSubstitutes.m \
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
    Resources/Document.gorm \
    Resources/pdf.tiff \
    Resources/PDFViewer.App.tiff

# ── gnustep-make rules ─────────────────────────────────────────────────────────
include GNUmakefile.preamble
include $(GNUSTEP_MAKEFILES)/application.make
