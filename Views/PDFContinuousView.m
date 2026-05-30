/*
    Project: PDFViewer
    Copyright (C) 2026 Andres Morales

    This program is free software; you can redistribute it and/or modify
    it under the terms of the GNU General Public License as published by
    the Free Software Foundation; either version 2 of the License, or
    (at your option) any later version.
*/
#import "PDFContinuousView.h"
#import "../Document/WindowController.h"
#import "../PDF/PDFDocument.h"
#import "../PDF/PDFPage.h"
#import "../PDF/PDFPageCache.h"

static const CGFloat kPageGap = 16.0;

@interface PDFContinuousView ()
{
    PDFDocument *_document;
    CGFloat      _zoomFactor;
    NSArray     *_pageRects;   /* NSValue(NSRect) — frame of each page in view coords */
}
@end

@implementation PDFContinuousView

- (instancetype)initWithFrame:(NSRect)frame
{
    self = [super initWithFrame:frame];
    return self;
}

- (BOOL)isFlipped { return YES; }
- (BOOL)isOpaque  { return YES; }
- (BOOL)acceptsFirstResponder { return YES; }

- (void)keyDown:(NSEvent *)event
{
    NSUInteger flags = [event modifierFlags] &
                       (NSCommandKeyMask | NSShiftKeyMask |
                        NSControlKeyMask | NSAlternateKeyMask);
    NSString  *chars = [event charactersIgnoringModifiers];
    unichar    ch    = ([chars length] > 0) ? [chars characterAtIndex:0] : 0;
    unsigned short code = [event keyCode];

    BOOL handled = YES;

    if (flags == 0) {
        switch (ch) {
            case NSLeftArrowFunctionKey:
            case NSUpArrowFunctionKey:
            case NSPageUpFunctionKey:
                [NSApp sendAction:@selector(goToPreviousPage:) to:nil from:self];
                break;
            case NSRightArrowFunctionKey:
            case NSDownArrowFunctionKey:
            case NSPageDownFunctionKey:
                [NSApp sendAction:@selector(goToNextPage:) to:nil from:self];
                break;
            case NSHomeFunctionKey:
                [NSApp sendAction:@selector(goToFirstPage:) to:nil from:self];
                break;
            case NSEndFunctionKey:
                [NSApp sendAction:@selector(goToLastPage:) to:nil from:self];
                break;
            default:
                handled = NO;
                break;
        }
    } else if (flags == NSCommandKeyMask) {
        /* Forward to PDFViewerController which routes to the correct
         * WindowController instance — avoids the GNUstep duplicate
         * windowController bug */
        id controller = [NSDocumentController sharedDocumentController];
        if (code == 24) {
            [controller zoomIn:self];
        } else if (code == 27) {
            [controller zoomOut:self];
        } else if (code == 29) {
            [controller zoomReset:self];
        } else {
            handled = NO;
        }
    } else {
        handled = NO;
    }

    if (!handled) {
        [super keyDown:event];
    }
}

/* ── Public ── */

- (void)loadDocument:(PDFDocument *)document zoomFactor:(CGFloat)zoom
{
    _document   = document;
    _zoomFactor = zoom;

    [self _layoutPages];
    [self setNeedsDisplay:YES];
}

- (void)scrollToPageIndex:(NSInteger)index
{
    if (_pageRects == nil || index < 0 ||
        index >= (NSInteger)[_pageRects count]) {
        return;
    }
    NSRect r = [[_pageRects objectAtIndex:(NSUInteger)index] rectValue];
    /* Add small top margin so the page isn't flush against the edge */
    r.origin.y    -= kPageGap / 2.0;
    r.size.height += kPageGap;
    [self scrollRectToVisible:r];
}

- (NSInteger)currentPageIndex
{
    if (_pageRects == nil) return 0;

    NSScrollView *sv  = [self enclosingScrollView];
    if (sv == nil) return 0;

    CGFloat midY = NSMidY([[sv contentView] documentVisibleRect]);

    NSInteger best  = 0;
    CGFloat bestDist = CGFLOAT_MAX;

    for (NSInteger i = 0; i < (NSInteger)[_pageRects count]; i++) {
        NSRect r    = [[_pageRects objectAtIndex:(NSUInteger)i] rectValue];
        CGFloat mid = NSMidY(r);
        CGFloat dist = fabs(mid - midY);
        if (dist < bestDist) {
            bestDist = dist;
            best     = i;
        }
    }
    return best;
}

/* ── Drawing ── */

- (void)drawRect:(NSRect)dirtyRect
{
    /* Background — same gray as the scroll view */
    [[NSColor colorWithDeviceWhite:0.55 alpha:1.0] setFill];
    NSRectFill(dirtyRect);

    if (_document == nil || _pageRects == nil) return;

    NSInteger count = [_document pageCount];

    for (NSInteger i = 0; i < count; i++) {
        NSRect pageFrame = [[_pageRects objectAtIndex:(NSUInteger)i] rectValue];

        if (!NSIntersectsRect(pageFrame, dirtyRect)) continue;

        /* White page background */
        [[NSColor whiteColor] setFill];
        NSRectFill(pageFrame);

        /* Render via cache */
        PDFPage *page = [_document pageAtIndex:i];
        if (page == nil) continue;

        CGFloat targetWidth = pageFrame.size.width;
        NSImage *image =
            [[PDFPageCache sharedCache] cachedImageForPage:page
                                                     width:targetWidth];
        if (image == nil) {
            image = [page renderAtWidth:targetWidth];
            if (image != nil) {
                [[PDFPageCache sharedCache] cacheImage:image
                                               forPage:page
                                                 width:targetWidth];
            }
        }

        if (image != nil) {
            [image drawInRect:pageFrame
                     fromRect:NSZeroRect
                    operation:NSCompositeSourceOver
                     fraction:1.0];
        }

        /* Subtle drop shadow / border */
        [[NSColor colorWithDeviceWhite:0.3 alpha:0.4] setStroke];
        [NSBezierPath strokeRect:NSInsetRect(pageFrame, -0.5, -0.5)];
    }
}

/* ── Private ── */

- (void)_layoutPages
{
    if (_document == nil) {
        _pageRects = nil;
        [self setFrameSize:NSMakeSize(0, 0)];
        return;
    }

    NSInteger count      = [_document pageCount];
    CGFloat   maxWidth   = 0.0;
    CGFloat   totalHeight = kPageGap;

    /* First pass: find the widest page */
    for (NSInteger i = 0; i < count; i++) {
        NSSize ps = [_document pageSizeAtIndex:i];
        CGFloat w = ceil(ps.width * _zoomFactor);
        if (w > maxWidth) maxWidth = w;
    }

    /* Add side padding so there's breathing room */
    CGFloat sidePad   = kPageGap * 2.0;
    CGFloat viewWidth = maxWidth + sidePad * 2.0;

    /* Also expand to fill the clip view if wider */
    NSScrollView *sv = [self enclosingScrollView];
    if (sv != nil) {
        CGFloat clipWidth = [[sv contentView] bounds].size.width;
        if (clipWidth > viewWidth) viewWidth = clipWidth;
    }

    /* Second pass: compute each page's centred rect */
    NSMutableArray *rects = [NSMutableArray arrayWithCapacity:(NSUInteger)count];

    for (NSInteger i = 0; i < count; i++) {
        NSSize ps = [_document pageSizeAtIndex:i];
        CGFloat pw = ceil(ps.width  * _zoomFactor);
        CGFloat ph = ceil(ps.height * _zoomFactor);

        CGFloat x = floor((viewWidth - pw) / 2.0);
        NSRect r  = NSMakeRect(x, totalHeight, pw, ph);
        [rects addObject:[NSValue valueWithRect:r]];

        totalHeight += ph + kPageGap;
    }

    _pageRects = [rects copy];
    [self setFrameSize:NSMakeSize(viewWidth, totalHeight)];
}

@end
