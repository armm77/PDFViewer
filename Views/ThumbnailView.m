/*
    Project: PDFViewer
    Copyright (C) 2026 Andres Morales

    This program is free software; you can redistribute it and/or modify
    it under the terms of the GNU General Public License as published by
    the Free Software Foundation; either version 2 of the License, or
    (at your option) any later version.
*/
#import "ThumbnailView.h"
#import "../PDF/PDFDocument.h"
#import "../PDF/PDFPage.h"
#import "../PDF/PDFPageCache.h"

static const CGFloat kThumbWidth   = 88.0;
static const CGFloat kThumbHeight  = 114.0;
static const CGFloat kLabelHeight  = 16.0;
static const CGFloat kRowPadding   = 8.0;
static const CGFloat kColumnWidth  = kThumbWidth + kRowPadding * 2.0;
static const CGFloat kRowHeight    = kRowPadding + kThumbHeight
                                     + 4.0 + kLabelHeight + kRowPadding;

/* ── ThumbnailCell ───────────────────────────────────────────────────
 *
 * Subclass of NSImageCell. NSImageCell handles image storage and
 * copy correctly in GNUstep. We override drawWithFrame: to add the
 * page number label below the image.
 * The page number is stored in the cell's string value.
 */
@interface ThumbnailCell : NSImageCell
@end

@implementation ThumbnailCell

- (void)drawWithFrame:(NSRect)cellFrame inView:(NSView *)view
{
    /* Background */
    if ([self isHighlighted]) {
        [[NSColor selectedControlColor] setFill];
        NSRectFill(cellFrame);
    } else {
        [[NSColor controlBackgroundColor] setFill];
        NSRectFill(cellFrame);
    }

    CGFloat cx = NSMidX(cellFrame);

    /* Thumbnail image */
    NSRect imgRect = NSMakeRect(
        floor(cx - kThumbWidth / 2.0),
        cellFrame.origin.y + kRowPadding,
        kThumbWidth,
        kThumbHeight);

    NSImage *img = [self image];
    if (img != nil) {
        [[NSColor lightGrayColor] setStroke];
        [NSBezierPath strokeRect:NSInsetRect(imgRect, -1, -1)];
        [img drawInRect:imgRect
               fromRect:NSZeroRect
              operation:NSCompositeSourceOver
               fraction:1.0];
    } else {
        [[NSColor whiteColor] setFill];
        NSRectFill(imgRect);
        [[NSColor lightGrayColor] setStroke];
        [NSBezierPath strokeRect:imgRect];
    }

    /* Page number label — stored as stringValue */
    NSString *num = [self stringValue];
    if ([num length] == 0) return;

    NSColor *textColor = [self isHighlighted]
                         ? [NSColor selectedControlTextColor]
                         : [NSColor controlTextColor];

    NSDictionary *attrs = [NSDictionary dictionaryWithObjectsAndKeys:
        [NSFont systemFontOfSize:10.0], NSFontAttributeName,
        textColor, NSForegroundColorAttributeName, nil];

    NSSize  sz  = [num sizeWithAttributes:attrs];
    NSRect  lbl = NSMakeRect(
        floor(cx - sz.width / 2.0),
        cellFrame.origin.y + kRowPadding + kThumbHeight + 4.0,
        sz.width, kLabelHeight);
    [num drawInRect:lbl withAttributes:attrs];
}

@end

/* ── ThumbnailView ───────────────────────────────────────────────── */

@implementation ThumbnailView

@synthesize delegate = _delegate;

- (instancetype)initWithFrame:(NSRect)frame
{
    self = [super initWithFrame:frame];
    if (!self) return nil;
    _selectedIndex = -1;
    [self _buildSubviews];
    return self;
}

- (void)reloadWithDocument:(PDFDocument *)document
{
    _document      = document;
    _selectedIndex = -1;
    [_tableView reloadData];
    /* Do NOT auto-select page 0 here — caller must call selectPageAtIndex:
     * to preserve the current page when toggling the sidebar. */
}

- (void)selectPageAtIndex:(NSInteger)index
{
    if (_document == nil) return;
    NSInteger count = [_document pageCount];
    if (count == 0 || index < 0 || index >= count) return;

    _selectedIndex = index;
    [_tableView selectRowIndexes:[NSIndexSet indexSetWithIndex:(NSUInteger)index]
            byExtendingSelection:NO];
    [_tableView scrollRowToVisible:index];
}

/* ── NSTableViewDataSource ── */

- (NSInteger)numberOfRowsInTableView:(NSTableView *)tv
{
    return (_document != nil) ? [_document pageCount] : 0;
}

/*
 * objectValueForTableColumn: is called once per visible cell.
 * We return an NSString (page number) — NSImageCell stores the image
 * separately via setImage: in willDisplayCell:.
 */
- (id)tableView:(NSTableView *)tv
objectValueForTableColumn:(NSTableColumn *)col
            row:(NSInteger)row
{
    return [NSString stringWithFormat:@"%ld", (long)(row + 1)];
}

/* ── NSTableViewDelegate ── */

- (void)tableView:(NSTableView *)tv
  willDisplayCell:(id)cell
   forTableColumn:(NSTableColumn *)col
              row:(NSInteger)row
{
    if (![cell isKindOfClass:[ThumbnailCell class]]) return;

    PDFPage *page = [_document pageAtIndex:row];
    NSImage *thumb = nil;

    if (page != nil) {
        thumb = [[PDFPageCache sharedCache]
                     cachedImageForPage:page width:kThumbWidth];
        if (thumb == nil) {
            thumb = [page renderAtWidth:kThumbWidth];
            if (thumb != nil) {
                [[PDFPageCache sharedCache] cacheImage:thumb
                                               forPage:page
                                                 width:kThumbWidth];
            }
        }
    }

    /* NSImageCell handles image storage and copy safely */
    [(ThumbnailCell *)cell setImage:thumb];
}

- (void)tableViewSelectionDidChange:(NSNotification *)notification
{
    NSInteger sel = [_tableView selectedRow];
    if (sel < 0) return;
    _selectedIndex = sel;
    if ([_delegate respondsToSelector:
            @selector(thumbnailView:didSelectPageAtIndex:)]) {
        [_delegate thumbnailView:self didSelectPageAtIndex:sel];
    }
}

- (CGFloat)tableView:(NSTableView *)tv heightOfRow:(NSInteger)row
{
    return kRowHeight;
}

/* ── Layout ── */

- (void)setFrame:(NSRect)frame
{
    [super setFrame:frame];
    [_scrollView setFrame:[self bounds]];
    [_tableView sizeToFit];
}

/* ── Private ── */

- (void)_buildSubviews
{
    _scrollView = [[NSScrollView alloc] initWithFrame:[self bounds]];
    [_scrollView setAutoresizingMask:NSViewWidthSizable | NSViewHeightSizable];
    [_scrollView setHasVerticalScroller:YES];
    [_scrollView setHasHorizontalScroller:NO];
    [_scrollView setAutohidesScrollers:YES];
    [_scrollView setDrawsBackground:YES];
    [_scrollView setBackgroundColor:[NSColor controlBackgroundColor]];

    NSTableColumn *col =
        [[NSTableColumn alloc] initWithIdentifier:@"Thumbnail"];
    [col setWidth:kColumnWidth];
    [col setDataCell:[[ThumbnailCell alloc] init]];

    _tableView = [[NSTableView alloc] initWithFrame:[self bounds]];
    [_tableView addTableColumn:col];
    [_tableView setHeaderView:nil];
    [_tableView setRowHeight:kRowHeight];
    [_tableView setDataSource:self];
    [_tableView setDelegate:self];
    [_tableView setAllowsMultipleSelection:NO];
    [_tableView setBackgroundColor:[NSColor controlBackgroundColor]];

    [_scrollView setDocumentView:_tableView];
    [self addSubview:_scrollView];
}

@end
