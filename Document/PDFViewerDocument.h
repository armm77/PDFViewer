/*
    Project: PDFViewer
    Copyright (C) 2026 Andres Morales

    This program is free software; you can redistribute it and/or modify
    it under the terms of the GNU General Public License as published by
    the Free Software Foundation; either version 2 of the License, or
    (at your option) any later version.
*/
#import <AppKit/AppKit.h>

@class PDFDocument;

@interface PDFViewerDocument : NSDocument
{
@private
    PDFDocument *_pdfDocument;

    /* Print panel — loaded from PrintPanel.gorm */
    IBOutlet NSPanel       *_printPanel;
    IBOutlet NSPopUpButton *_printerPopup;
    IBOutlet NSMatrix      *_radioMatrix;   /* radio: All / Current / Range */
    IBOutlet NSTextField   *_fromField;     /* "from" page number           */
    IBOutlet NSTextField   *_toField;       /* "to"   page number           */

    /* Print progress panel (built in code) */
    NSPanel     *_printProgressPanel;
    NSTextField *_printProgressLabel;
    NSTask      *_printTask;

    /* State set before opening the panel */
    NSInteger _currentPage;
    NSInteger _pageCount;
}

/** The parsed PDF document. Available after -readFromFile:ofType:. */
@property (nonatomic, readonly, strong) PDFDocument *pdfDocument;

/** Filename without extension, used as the window title. */
- (NSString *)displayName;

/**
 * Called by PDFViewerController to open the print panel.
 * Not an IBAction — the menu is wired to PDFViewerController.
 */
- (void)_runPrint;

/** Stops the modal with code 1 — wired to the Print button in PrintPanel.gorm. */
- (IBAction)confirmPrint:(id)sender;

/** Stops the modal with code 0 — wired to the Cancel button in PrintPanel.gorm. */
- (IBAction)cancelPrint:(id)sender;

/** Enables/disables range fields when the Range radio is selected. */
- (IBAction)radioChanged:(id)sender;

/** Called when the user changes the selected printer — wired to NSPopUpButton. */
- (IBAction)printerChanged:(id)sender;

/** Cancels an in-progress lpr job. */
- (IBAction)cancelPrintJob:(id)sender;

/** Enables/disables menu items. */
- (BOOL)validateMenuItem:(NSMenuItem *)menuItem;

@end
