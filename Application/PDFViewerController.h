/*
    Project: PDFViewer
    Copyright (C) 2020-2026 Andres Morales

    This program is free software; you can redistribute it and/or modify
    it under the terms of the GNU General Public License as published by
    the Free Software Foundation; either version 2 of the License, or
    (at your option) any later version.
*/
#import <AppKit/AppKit.h>

@class AboutPanel;
@class InfoPanel;
@class FontsInfoPanel;
@class PDFViewerDocument;
@class PreferencesPanel;

@interface PDFViewerController : NSDocumentController <NSApplicationDelegate>
{
@private
    IBOutlet AboutPanel       *_aboutPanel;
    IBOutlet NSTextField      *_verField;
    IBOutlet NSTextField      *_copyrightField;
    IBOutlet InfoPanel        *_infoPanel;
    IBOutlet NSPanel          *_preferencesPanel;
}

- (Class)documentClassForType:(NSString *)typeName;
- (NSString *)defaultType;

/** The document in use, or nil when none is open. */
+ (PDFViewerDocument *)frontDocument;

- (IBAction)showAboutPanel:(id)sender;
- (IBAction)showInfoPanel:(id)sender;
- (IBAction)showFontsInfoPanel:(id)sender;
- (IBAction)showPreferences:(id)sender;
- (IBAction)zoomIn:(id)sender;
- (IBAction)zoomOut:(id)sender;
- (IBAction)zoomReset:(id)sender;
- (IBAction)zoomFitWidth:(id)sender;
- (IBAction)zoomFitPage:(id)sender;
- (IBAction)goBack:(id)sender;
- (IBAction)goForward:(id)sender;
- (IBAction)showPrintPanel:(id)sender;
- (IBAction)performFind:(id)sender;
- (IBAction)findNext:(id)sender;
- (IBAction)findPrevious:(id)sender;

/** Window menu → Cycle Windows (Cmd-`) */
- (IBAction)cycleWindows:(id)sender;

@end
