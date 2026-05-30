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

/**
 * PDFPrintView
 *
 * A paginated NSView used exclusively for printing.
 * Each "page" in the print job corresponds to one PDF page.
 *
 * Strategy: render each PDF page via Poppler at 150 DPI
 * (1.5 × 72 pt/in scale) for a good balance of quality and speed.
 * The view reports its page count to NSPrintOperation via
 * -knowsPageRange: and advances the content in -rectForPage:.
 */
@interface PDFPrintView : NSView
{
@private
    PDFDocument *_document;
    NSInteger    _firstPage;
    NSInteger    _lastPage;
    NSInteger    _currentPage;
    NSSize       _paperSize;
    NSArray     *_pageImageCache;  /* NSImage per page, pre-rendered in init */
}

/**
 * Designated initialiser.
 *
 * @param document  The PDF document to print.
 * @param firstPage Zero-based index of the first page to print.
 * @param lastPage  Zero-based index of the last page to print.
 */
- (instancetype)initWithDocument:(PDFDocument *)document
                       firstPage:(NSInteger)firstPage
                        lastPage:(NSInteger)lastPage;

@end
