/*
    Project: PDFViewer
    Copyright (C) 2026 Andres Morales

    This program is free software; you can redistribute it and/or modify
    it under the terms of the GNU General Public License as published by
    the Free Software Foundation; either version 2 of the License, or
    (at your option) any later version.
*/
#import "PDFPrintView.h"
#import "../PDF/PDFDocument.h"
#import "../PDF/PDFPage.h"

/* 150 DPI for print quality */
static const CGFloat kPrintDPI   = 150.0;
static const CGFloat kScreenDPI  =  72.0;

@implementation PDFPrintView

- (instancetype)initWithDocument:(PDFDocument *)document
                       firstPage:(NSInteger)firstPage
                        lastPage:(NSInteger)lastPage
{
    NSParameterAssert(document != nil);
    NSParameterAssert(firstPage >= 0);
    NSParameterAssert(lastPage  >= firstPage);
    NSParameterAssert(lastPage  <  [document pageCount]);

    NSPrintInfo *pi  = [NSPrintInfo sharedPrintInfo];
    NSSize       paper = [pi paperSize];
    if (paper.width <= 0.0 || paper.height <= 0.0) {
        paper = NSMakeSize(595.0, 842.0);
    }

    NSInteger pageCount = lastPage - firstPage + 1;
    NSRect frame = NSMakeRect(0, 0, paper.width, paper.height * pageCount);

    self = [super initWithFrame:frame];
    if (self == nil) return nil;

    _document    = document;
    _firstPage   = firstPage;
    _lastPage    = lastPage;
    _currentPage = firstPage;
    _paperSize   = paper;

    /* Pre-render all pages into a cache array.
     * Done once here rather than on every drawRect: call — prevents
     * repeated Cairo/Poppler calls that saturate the CPU. */
    NSLog(@"[PDFPrintView] pre-rendering %ld pages…", (long)pageCount);
    NSMutableArray *cache = [NSMutableArray arrayWithCapacity:(NSUInteger)pageCount];

    for (NSInteger i = firstPage; i <= lastPage; i++) {
        PDFPage *page  = [document pageAtIndex:i];
        NSImage *image = nil;

        if (page != nil) {
            NSSize pgSize = [document pageSizeAtIndex:i];
            if (pgSize.width > 0.0 && pgSize.height > 0.0) {
                CGFloat scaleX = paper.width  / pgSize.width;
                CGFloat scaleY = paper.height / pgSize.height;
                CGFloat scale  = MIN(scaleX, scaleY);
                CGFloat renderW = pgSize.width * scale * (kPrintDPI / kScreenDPI);
                image = [page renderAtWidth:renderW];
            }
        }

        [cache addObject:(image != nil ? image : [NSNull null])];
    }

    _pageImageCache = [cache copy];
    NSLog(@"[PDFPrintView] pre-render complete");

    return self;
}

- (BOOL)isFlipped { return YES; }

/* ── Pagination ── */

- (BOOL)knowsPageRange:(NSRangePointer)range
{
    range->location = 1;
    range->length   = (NSUInteger)(_lastPage - _firstPage + 1);
    return YES;
}

- (NSRect)rectForPage:(NSInteger)pageNumber
{
    _currentPage = _firstPage + (pageNumber - 1);
    CGFloat y    = _paperSize.height * (pageNumber - 1);
    return NSMakeRect(0, y, _paperSize.width, _paperSize.height);
}

/* ── Drawing ── */

- (void)drawRect:(NSRect)dirtyRect
{
    [[NSColor whiteColor] setFill];
    NSRectFill(dirtyRect);

    /* Get cached image for this page */
    NSInteger cacheIdx = _currentPage - _firstPage;
    if (cacheIdx < 0 || cacheIdx >= (NSInteger)[_pageImageCache count]) return;

    id obj = _pageImageCache[(NSUInteger)cacheIdx];
    if (![obj isKindOfClass:[NSImage class]]) return;

    NSImage *image = (NSImage *)obj;

    /* Destination rect: image in paper points, centred */
    NSSize pgSize = [_document pageSizeAtIndex:_currentPage];
    if (pgSize.width <= 0.0 || pgSize.height <= 0.0) return;

    CGFloat scaleX = _paperSize.width  / pgSize.width;
    CGFloat scaleY = _paperSize.height / pgSize.height;
    CGFloat scale  = MIN(scaleX, scaleY);

    CGFloat dstW = pgSize.width  * scale;
    CGFloat dstH = pgSize.height * scale;
    CGFloat dstX = floor((_paperSize.width  - dstW) / 2.0);

    NSInteger pageNumber  = _currentPage - _firstPage + 1;
    CGFloat   pageOriginY = _paperSize.height * (pageNumber - 1);
    CGFloat   dstY        = pageOriginY + floor((_paperSize.height - dstH) / 2.0);

    [image drawInRect:NSMakeRect(dstX, dstY, dstW, dstH)
             fromRect:NSZeroRect
            operation:NSCompositeSourceOver
             fraction:1.0];
}

@end
