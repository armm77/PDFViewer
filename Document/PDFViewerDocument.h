/*
    Project: PDFViewer
    Copyright (C) 2020-2026 Andres Morales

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

    /* Password panel (built in code) */
    NSPanel           *_passwordPanel;
    NSSecureTextField *_passwordField;

    /* Print panel — loaded from PrintPanel.gorm */
    NSArray                *_printNibObjects;
    IBOutlet NSPanel       *_printPanel;
    IBOutlet NSPopUpButton *_printerPopup;
    IBOutlet NSMatrix      *_radioMatrix;   /* radio: All / Current / Range */
    IBOutlet NSTextField   *_fromField;     /* "from" page number           */
    IBOutlet NSTextField   *_toField;       /* "to"   page number           */

    /* Print progress panel (built in code) */
    NSPanel     *_printProgressPanel;
    NSTextField *_printProgressLabel;
    NSTask      *_printTask;
}

/** The parsed PDF document. Available after -readFromFile:ofType:. */
@property (nonatomic, readonly, strong) PDFDocument *pdfDocument;

/** Filename without extension, used as the window title. */
- (NSString *)displayName;
- (void)_runPrint;

- (IBAction)confirmPrint:(id)sender;
- (IBAction)cancelPrint:(id)sender;
- (IBAction)radioChanged:(id)sender;
- (IBAction)printerChanged:(id)sender;
- (IBAction)cancelPrintJob:(id)sender;

/** Enables/disables menu items. */
- (BOOL)validateMenuItem:(NSMenuItem *)menuItem;

@end
