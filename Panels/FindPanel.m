/*
    Project: PDFViewer
    Copyright (C) 2026 Andres Morales

    This program is free software; you can redistribute it and/or modify
    it under the terms of the GNU General Public License as published by
    the Free Software Foundation; either version 2 of the License, or
    (at your option) any later version.
*/
#import "FindPanel.h"

@interface FindPanel () <NSTextFieldDelegate>
@end

@implementation FindPanel

/* ── Singleton ── */

+ (instancetype)sharedPanel
{
    static FindPanel *instance = nil;
    if (instance == nil) {
        instance = [[FindPanel alloc] _initPanel];
    }
    return instance;
}

/* ── Private designated initialiser ── */

- (instancetype)_initPanel
{
    NSRect frame = NSMakeRect(0, 0, 360, 52);

    self = [super initWithContentRect:frame
                            styleMask:NSTitledWindowMask
                                     | NSClosableWindowMask
                                     | NSUtilityWindowMask
                            backing:NSBackingStoreBuffered
                              defer:NO];
    if (self == nil) {
        return nil;
    }

    [self setTitle:@"Find"];
    [self setFloatingPanel:YES];
    [self setBecomesKeyOnlyIfNeeded:YES];
    [self setReleasedWhenClosed:NO];

    [self _buildUI];

    return self;
}

- (void)_buildUI
{
    NSView *content = [self contentView];

    /* Search field */
    _searchField = [[NSTextField alloc]
                        initWithFrame:NSMakeRect(8, 20, 220, 22)];
    [_searchField setPlaceholderString:@"Search…"];
    [_searchField setDelegate:self];
    [_searchField setTarget:self];
    [_searchField setAction:@selector(_searchFieldAction:)];
    [content addSubview:_searchField];

    /* Previous button */
    _prevButton = [[NSButton alloc]
                       initWithFrame:NSMakeRect(235, 20, 28, 22)];
    [_prevButton setTitle:@"◀"];
    [_prevButton setBezelStyle:NSNeXTBezelStyle];
    [_prevButton setTarget:self];
    [_prevButton setAction:@selector(_prevMatch:)];
    [content addSubview:_prevButton];

    /* Next button */
    _nextButton = [[NSButton alloc]
                       initWithFrame:NSMakeRect(266, 20, 28, 22)];
    [_nextButton setTitle:@"▶"];
    [_nextButton setBezelStyle:NSNeXTBezelStyle];
    [_nextButton setTarget:self];
    [_nextButton setAction:@selector(_nextMatch:)];
    [content addSubview:_nextButton];

    /* Done button */
    _closeButton = [[NSButton alloc]
                        initWithFrame:NSMakeRect(300, 20, 52, 22)];
    [_closeButton setTitle:@"Done"];
    [_closeButton setBezelStyle:NSNeXTBezelStyle];
    [_closeButton setTarget:self];
    [_closeButton setAction:@selector(_closePanel:)];
    [content addSubview:_closeButton];

    /* Status label */
    _statusLabel = [[NSTextField alloc]
                        initWithFrame:NSMakeRect(8, 4, 344, 14)];
    [_statusLabel setEditable:NO];
    [_statusLabel setSelectable:NO];
    [_statusLabel setBezeled:NO];
    [_statusLabel setDrawsBackground:NO];
    [_statusLabel setFont:[NSFont systemFontOfSize:10.0]];
    [_statusLabel setStringValue:@""];
    [content addSubview:_statusLabel];
}

/* ── Public API ── */

- (NSString *)searchString
{
    return [_searchField stringValue];
}

- (void)setStatusText:(NSString *)text
{
    [_statusLabel setStringValue:(text != nil ? text : @"")];
}

- (void)focusSearchField
{
    [self makeFirstResponder:_searchField];
    [_searchField selectText:nil];
}

/* ── NSTextFieldDelegate — incremental search ── */

- (void)controlTextDidChange:(NSNotification *)notification
{
    NSString *query = [_searchField stringValue];

    if ([query length] == 0) {
        /* Clear immediately when field is emptied */
        [NSApp sendAction:@selector(clearSearch:) to:nil from:self];
        return;
    }

    /* Debounce: cancel any pending search and schedule a new one after
     * 300 ms so we don't search on every keystroke in long documents. */
    [NSObject cancelPreviousPerformRequestsWithTarget:self
                                             selector:@selector(_performIncrementalSearch)
                                               object:nil];
    [self performSelector:@selector(_performIncrementalSearch)
               withObject:nil
               afterDelay:0.3];
}

- (void)_performIncrementalSearch
{
    if ([[_searchField stringValue] length] == 0) return;
    [NSApp sendAction:@selector(findNext:) to:nil from:self];
}

/* ── Private actions ── */

- (void)_searchFieldAction:(id)sender
{
    /* Return pressed in search field → find next */
    [NSApp sendAction:@selector(findNext:) to:nil from:self];
}

- (void)_prevMatch:(id)sender
{
    [NSApp sendAction:@selector(findPrevious:) to:nil from:self];
}

- (void)_nextMatch:(id)sender
{
    [NSApp sendAction:@selector(findNext:) to:nil from:self];
}

- (void)_closePanel:(id)sender
{
    [self orderOut:sender];
    [NSApp sendAction:@selector(clearSearch:) to:nil from:self];
}



@end
