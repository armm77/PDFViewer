/*
    Project: PDFViewer
    Copyright (C) 2026 Andres Morales

    This program is free software; you can redistribute it and/or modify
    it under the terms of the GNU General Public License as published by
    the Free Software Foundation; either version 2 of the License, or
    (at your option) any later version.
*/
#import <AppKit/AppKit.h>

/**
 * PDFPrintAccessoryView
 *
 * Accessory view for NSPrintPanel offering four page-range options:
 *   • All pages
 *   • Current page
 *   • Page range (From / To fields)
 *
 * After the user dismisses the panel, read -firstPageIndex and
 * -lastPageIndex (0-based) to determine the range to print.
 */
@interface PDFPrintAccessoryView : NSView
{
@private
    NSMatrix     *_radioMatrix;
    NSButtonCell *_allPagesCell;
    NSButtonCell *_currentPageCell;
    NSButtonCell *_rangeCell;
    NSTextField  *_fromField;
    NSTextField  *_toField;
    NSInteger     _currentPage;   /* 0-based, set by caller */
    NSInteger     _pageCount;     /* total pages, set by caller */
}

/**
 * Set before running the print panel so the "Current page" option
 * and the range fields can be pre-populated correctly.
 */
- (void)setCurrentPage:(NSInteger)page pageCount:(NSInteger)count;

/** 0-based index of the first page to print. */
- (NSInteger)firstPageIndex;

/** 0-based index of the last page to print. */
- (NSInteger)lastPageIndex;

@end
