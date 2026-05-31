/*
    Project: PDFViewer
    Copyright (C) 2026 Andres Morales

    This program is free software; you can redistribute it and/or modify
    it under the terms of the GNU General Public License as published by
    the Free Software Foundation; either version 2 of the License, or
    (at your option) any later version.
*/
#import <AppKit/AppKit.h>

@class AboutPanel;
@class InfoPanel;
@class FontsInfoPanel;
@class PreferencesPanel;

/**
 * PDFViewerController
 *
 * Central application controller — MVC pattern.
 * Subclasses NSDocumentController and acts as NSApplicationDelegate.
 *
 * Panel loading follows the Grab.app pattern:
 *   - Each panel is an IBOutlet on this controller.
 *   - loadNibNamed:owner:self wires the outlet on first call.
 *   - Subsequent calls go straight to makeKeyAndOrderFront:.
 *
 * Outlets (connected via loadNibNamed:owner:self at runtime):
 *   _aboutPanel        AboutPanel   ← AboutPanel.gorm
 *   _infoPanel         InfoPanel    ← InfoPanel.gorm
 *   _preferencesPanel  NSPanel      ← Preferences.gorm
 */
@interface PDFViewerController : NSDocumentController <NSApplicationDelegate>
{
@private
    IBOutlet AboutPanel       *_aboutPanel;
    IBOutlet NSTextField      *_verField;
    IBOutlet NSTextField      *_copyrightField;
    IBOutlet InfoPanel        *_infoPanel;
    IBOutlet NSPanel          *_preferencesPanel;
}

/* ── NSDocumentController overrides ── */
- (Class)documentClassForType:(NSString *)typeName;
- (NSString *)defaultType;
- (NSArray *)fileExtensionsFromType:(NSString *)typeName;
- (NSString *)typeFromFileExtension:(NSString *)extension;

/* ── Menu actions ── */

/** PDFViewer menu → About… — shows application information. */
- (IBAction)showAboutPanel:(id)sender;

/** Info menu → Info Panel… — shows frontmost document metadata. */
- (IBAction)showInfoPanel:(id)sender;
- (IBAction)showFontsInfoPanel:(id)sender;

/** PDFViewer menu → Preferences… */
- (IBAction)showPreferences:(id)sender;

/* ── Zoom / Find forwarding to front window ── */
- (IBAction)zoomIn:(id)sender;
- (IBAction)zoomOut:(id)sender;
- (IBAction)zoomReset:(id)sender;
- (IBAction)zoomFitWidth:(id)sender;
- (IBAction)zoomFitPage:(id)sender;
- (IBAction)goBack:(id)sender;
- (IBAction)goForward:(id)sender;
/** File menu → Print — loads PrintPanel.gorm and runs it as modal. */
- (IBAction)showPrintPanel:(id)sender;
- (IBAction)performFind:(id)sender;
- (IBAction)findNext:(id)sender;
- (IBAction)findPrevious:(id)sender;

/** Window menu → Cycle Windows (Cmd-`) */
- (IBAction)cycleWindows:(id)sender;

@end
