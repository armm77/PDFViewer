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
 * FontsInfoPanel
 *
 * Floating panel that lists the fonts used by the frontmost PDF document.
 * Built entirely in code — no .gorm needed.
 *
 * Columns:
 *   Font      — embedded font name as declared in the PDF.
 *   FontType  — type string (Type 1, TrueType, …).
 *   Used      — actual/substitution font used for rendering.
 */
@interface FontsInfoPanel : NSPanel
                           <NSTableViewDataSource,
                            NSTableViewDelegate>
{
@private
    NSTableView  *_tableView;
    NSArray      *_fontInfos;   /* array of NSDictionary {font, type, used} */
}

/** Returns the shared panel, creating it on first call. */
+ (instancetype)sharedPanel;

/** Reloads font data from the frontmost PDF document. */
- (void)refresh;

@end
