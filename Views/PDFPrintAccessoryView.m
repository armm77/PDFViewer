/*
    Project: PDFViewer
    Copyright (C) 2026 Andres Morales

    This program is free software; you can redistribute it and/or modify
    it under the terms of the GNU General Public License as published by
    the Free Software Foundation; either version 2 of the License, or
    (at your option) any later version.
*/
#import "PDFPrintAccessoryView.h"

static const NSInteger kTagAllPages     = 0;
static const NSInteger kTagCurrentPage  = 1;
static const NSInteger kTagRange        = 2;

@interface PDFPrintAccessoryView ()
- (void)_buildControls;
- (void)_radioChanged:(id)sender;
@end

@implementation PDFPrintAccessoryView

- (instancetype)init
{
    self = [super initWithFrame:NSMakeRect(0, 0, 320, 90)];
    if (self == nil) return nil;
    _currentPage = 0;
    _pageCount   = 1;
    [self _buildControls];
    return self;
}

- (void)setCurrentPage:(NSInteger)page pageCount:(NSInteger)count
{
    _currentPage = page;
    _pageCount   = count;

    /* Update current page cell title */
    NSString *title = [NSString stringWithFormat:@"Current page (%ld)",
                       (long)(page + 1)];
    [_currentPageCell setTitle:title];

    /* Pre-populate range fields */
    [_fromField setIntegerValue:page + 1];
    [_toField   setIntegerValue:count];

    [_radioMatrix setNeedsDisplay:YES];
}

- (NSInteger)firstPageIndex
{
    NSInteger tag = [[_radioMatrix selectedCell] tag];
    switch (tag) {
        case kTagCurrentPage: return _currentPage;
        case kTagRange: {
            NSInteger from = [_fromField integerValue] - 1;
            return MAX(0, MIN(from, _pageCount - 1));
        }
        default: return 0;   /* all pages */
    }
}

- (NSInteger)lastPageIndex
{
    NSInteger tag = [[_radioMatrix selectedCell] tag];
    switch (tag) {
        case kTagCurrentPage: return _currentPage;
        case kTagRange: {
            NSInteger to = [_toField integerValue] - 1;
            return MAX(0, MIN(to, _pageCount - 1));
        }
        default: return _pageCount - 1;   /* all pages */
    }
}

- (void)_buildControls
{
    /* ── Label ── */
    NSTextField *label = [[NSTextField alloc]
                            initWithFrame:NSMakeRect(8, 68, 200, 16)];
    [label setStringValue:@"Pages to Print:"];
    [label setFont:[NSFont boldSystemFontOfSize:11.0]];
    [label setEditable:NO];
    [label setSelectable:NO];
    [label setBezeled:NO];
    [label setDrawsBackground:NO];
    [self addSubview:label];

    /* ── Radio cells ── */
    _allPagesCell = [[NSButtonCell alloc] init];
    [_allPagesCell setTitle:@"All pages"];
    [_allPagesCell setButtonType:NSRadioButton];
    [_allPagesCell setTag:kTagAllPages];

    _currentPageCell = [[NSButtonCell alloc] init];
    [_currentPageCell setTitle:@"Current page"];
    [_currentPageCell setButtonType:NSRadioButton];
    [_currentPageCell setTag:kTagCurrentPage];

    _rangeCell = [[NSButtonCell alloc] init];
    [_rangeCell setTitle:@"Pages from:"];
    [_rangeCell setButtonType:NSRadioButton];
    [_rangeCell setTag:kTagRange];

    /* ── Matrix: 3 rows × 1 column ── */
    _radioMatrix = [[NSMatrix alloc]
                        initWithFrame:NSMakeRect(8, 8, 140, 58)
                                 mode:NSRadioModeMatrix
                            prototype:_allPagesCell
                         numberOfRows:3
                      numberOfColumns:1];

    [_radioMatrix putCell:_allPagesCell    atRow:0 column:0];
    [_radioMatrix putCell:_currentPageCell atRow:1 column:0];
    [_radioMatrix putCell:_rangeCell       atRow:2 column:0];
    [_radioMatrix setCellSize:NSMakeSize(140, 18)];
    [_radioMatrix setIntercellSpacing:NSMakeSize(0, 1)];
    [_radioMatrix selectCellWithTag:kTagAllPages];
    [_radioMatrix setTarget:self];
    [_radioMatrix setAction:@selector(_radioChanged:)];
    [self addSubview:_radioMatrix];

    /* ── Range fields ── */
    /* "from" field */
    _fromField = [[NSTextField alloc]
                    initWithFrame:NSMakeRect(158, 12, 40, 18)];
    [_fromField setFont:[NSFont systemFontOfSize:11.0]];
    [_fromField setAlignment:NSCenterTextAlignment];
    [_fromField setIntegerValue:1];
    [_fromField setEnabled:NO];
    [self addSubview:_fromField];

    NSTextField *toLabel = [[NSTextField alloc]
                              initWithFrame:NSMakeRect(202, 12, 20, 18)];
    [toLabel setStringValue:@"to:"];
    [toLabel setFont:[NSFont systemFontOfSize:11.0]];
    [toLabel setEditable:NO];
    [toLabel setSelectable:NO];
    [toLabel setBezeled:NO];
    [toLabel setDrawsBackground:NO];
    [self addSubview:toLabel];

    /* "to" field */
    _toField = [[NSTextField alloc]
                  initWithFrame:NSMakeRect(226, 12, 40, 18)];
    [_toField setFont:[NSFont systemFontOfSize:11.0]];
    [_toField setAlignment:NSCenterTextAlignment];
    [_toField setIntegerValue:1];
    [_toField setEnabled:NO];
    [self addSubview:_toField];
}

- (void)_radioChanged:(id)sender
{
    BOOL rangeSelected = [[_radioMatrix selectedCell] tag] == kTagRange;
    [_fromField setEnabled:rangeSelected];
    [_toField   setEnabled:rangeSelected];
    if (rangeSelected) {
        [[self window] makeFirstResponder:_fromField];
    }
}

@end
