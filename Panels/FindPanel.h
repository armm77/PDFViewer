/*
    Project: PDFViewer
    Copyright (C) 2020-2026 Andres Morales

    This program is free software; you can redistribute it and/or modify
    it under the terms of the GNU General Public License as published by
    the Free Software Foundation; either version 2 of the License, or
    (at your option) any later version.
*/
#import <AppKit/AppKit.h>

/**
 * FindPanel
 *
 * Floating panel for text search within a PDF page.
 * Built entirely in code (no .gorm needed).
 *
 * The panel communicates with the active WindowController via
 * the NSApplication responder chain using the action:
 *   -performSearch:sender:
 *
 * This avoids direct coupling between FindPanel and WindowController.
 */
@interface FindPanel : NSPanel
{
@private
    NSTextField *_searchField;
    NSTextField *_statusLabel;
    NSButton    *_prevButton;
    NSButton    *_nextButton;
    NSButton    *_closeButton;
}

/** Returns the shared Find panel, creating it on first call. */
+ (instancetype)sharedPanel;

/** The current search string entered by the user. */
- (NSString *)searchString;
- (void)setSearchString:(NSString *)text;

/** Updates the status label (e.g. "3 of 12 matches"). */
- (void)setStatusText:(NSString *)text;

/** Makes the search field first responder. */
- (void)focusSearchField;

@end
