/*
    Project: PDFViewer
    Copyright (C) 2026 Andres Morales

    This program is free software; you can redistribute it and/or modify
    it under the terms of the GNU General Public License as published by
    the Free Software Foundation; either version 2 of the License, or
    (at your option) any later version.
*/
#import "FontsInfoPanel.h"
#import "../Document/PDFViewerDocument.h"
#import "../PDF/PDFDocument.h"

/* ── Helper: frontmost PDF document (same pattern as InfoPanel) ── */

static PDFViewerDocument *
FrontmostPDFDocument(void)
{
    for (NSWindow *win in [NSApp orderedWindows]) {
        if (![win isVisible]) continue;
        id delegate = [win windowController];
        if ([delegate respondsToSelector:@selector(document)]) {
            id doc = [delegate document];
            if ([doc isKindOfClass:[PDFViewerDocument class]])
                return (PDFViewerDocument *)doc;
        }
    }

    /* Fallback: shared document controller (GORM migration robustness) */
    NSDocumentController *dc = [NSDocumentController sharedDocumentController];
    id current = [dc currentDocument];
    if ([current isKindOfClass:[PDFViewerDocument class]]) {
        return (PDFViewerDocument *)current;
    }
    for (id doc in [dc documents]) {
        if ([doc isKindOfClass:[PDFViewerDocument class]]) {
            return (PDFViewerDocument *)doc;
        }
    }
    return nil;
}

/* ── Column identifiers ── */

static NSString * const kColFont = @"font";
static NSString * const kColType = @"type";
static NSString * const kColUsed = @"used";

/* ── Implementation ── */

@implementation FontsInfoPanel

+ (instancetype)sharedPanel
{
    static FontsInfoPanel *instance = nil;
    if (instance == nil) {
        instance = [[FontsInfoPanel alloc] _initPanel];
    }
    return instance;
}

- (instancetype)_initPanel
{
    NSRect frame = NSMakeRect(0, 0, 500, 320);

    self = [super initWithContentRect:frame
                            styleMask:NSTitledWindowMask
                                     | NSClosableWindowMask
                                     | NSResizableWindowMask
                                     | NSUtilityWindowMask
                            backing:NSBackingStoreBuffered
                              defer:NO];
    if (self == nil) return nil;

    [self setTitle:@"Fonts Info"];
    [self setFloatingPanel:YES];
    [self setReleasedWhenClosed:NO];
    [self setMinSize:NSMakeSize(360, 200)];

    _fontInfos = [NSArray array];
    [self _buildUI];

    [[NSNotificationCenter defaultCenter]
            addObserver:self
               selector:@selector(_activeDocumentDidChange:)
                   name:NSWindowDidBecomeMainNotification
                 object:nil];
    [[NSNotificationCenter defaultCenter]
            addObserver:self
               selector:@selector(_activeDocumentDidChange:)
                   name:NSWindowWillCloseNotification
                 object:nil];

    return self;
}

- (void)dealloc
{
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

/* ── UI construction ── */

- (void)_buildUI
{
    NSView *content = [self contentView];
    NSRect  bounds  = [content bounds];

    /* ── Table ── */
    NSScrollView *scrollView = [[NSScrollView alloc]
        initWithFrame:NSMakeRect(0, 36, bounds.size.width,
                                 bounds.size.height - 36)];
    [scrollView setAutoresizingMask:NSViewWidthSizable | NSViewHeightSizable];
    [scrollView setHasVerticalScroller:YES];
    [scrollView setHasHorizontalScroller:NO];

    _tableView = [[NSTableView alloc]
        initWithFrame:[[scrollView contentView] bounds]];
    [_tableView setDataSource:self];
    [_tableView setDelegate:self];
    [_tableView setAllowsColumnReordering:NO];
    [_tableView setAllowsColumnResizing:YES];
    [_tableView setAllowsMultipleSelection:NO];
    [_tableView setUsesAlternatingRowBackgroundColors:YES];

    /* Column: Font */
    NSTableColumn *colFont = [[NSTableColumn alloc] initWithIdentifier:kColFont];
    [[colFont headerCell] setStringValue:@"Font"];
    [colFont setWidth:170.0];
    [colFont setMinWidth:80.0];
    [_tableView addTableColumn:colFont];

    /* Column: FontType */
    NSTableColumn *colType = [[NSTableColumn alloc] initWithIdentifier:kColType];
    [[colType headerCell] setStringValue:@"FontType"];
    [colType setWidth:110.0];
    [colType setMinWidth:60.0];
    [_tableView addTableColumn:colType];

    /* Column: Used */
    NSTableColumn *colUsed = [[NSTableColumn alloc] initWithIdentifier:kColUsed];
    [[colUsed headerCell] setStringValue:@"Used"];
    [colUsed setWidth:170.0];
    [colUsed setMinWidth:80.0];
    [_tableView addTableColumn:colUsed];

    [scrollView setDocumentView:_tableView];
    [content addSubview:scrollView];

    /* ── Bottom bar: "List all Fonts" + "Ok" ── */
    NSButton *listBtn = [[NSButton alloc]
        initWithFrame:NSMakeRect(8, 8, 100, 22)];
    [listBtn setTitle:@"List all Fonts"];
    [listBtn setBezelStyle:NSNeXTBezelStyle];
    [listBtn setTarget:self];
    [listBtn setAction:@selector(refresh)];
    [listBtn setAutoresizingMask:NSViewMaxXMargin | NSViewMaxYMargin];
    [content addSubview:listBtn];

    NSButton *okBtn = [[NSButton alloc]
        initWithFrame:NSMakeRect(bounds.size.width - 60, 8, 52, 22)];
    [okBtn setTitle:@"Ok"];
    [okBtn setBezelStyle:NSNeXTBezelStyle];
    [okBtn setTarget:self];
    [okBtn setAction:@selector(_close:)];
    [okBtn setAutoresizingMask:NSViewMinXMargin | NSViewMaxYMargin];
    [content addSubview:okBtn];
}

/* ── Public ── */

- (void)refresh
{
    PDFViewerDocument *doc = FrontmostPDFDocument();
    PDFDocument       *pdf = [doc pdfDocument];

    if (pdf == nil) {
        _fontInfos = [NSArray array];
    } else {
        _fontInfos = [pdf fontInfos];
    }
    [_tableView reloadData];
}

/* ── NSTableViewDataSource ── */

- (NSInteger)numberOfRowsInTableView:(NSTableView *)tv
{
    return (NSInteger)[_fontInfos count];
}

- (id)           tableView:(NSTableView *)tv
 objectValueForTableColumn:(NSTableColumn *)col
                       row:(NSInteger)row
{
    if (row < 0 || (NSUInteger)row >= [_fontInfos count]) return @"";
    NSDictionary *info = _fontInfos[(NSUInteger)row];
    return info[[col identifier]];
}

/* ── Private ── */

- (void)_close:(id)sender
{
    [self orderOut:sender];
}

- (void)_activeDocumentDidChange:(NSNotification *)note
{
    if ([self isVisible]) {
        [self performSelector:@selector(refresh)
                   withObject:nil
                   afterDelay:0.0];
    }
}

@end
