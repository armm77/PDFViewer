/*
    Project: PDFViewer
    Copyright (C) 2020-2026 Andres Morales

    This program is free software; you can redistribute it and/or modify
    it under the terms of the GNU General Public License as published by
    the Free Software Foundation; either version 2 of the License, or
    (at your option) any later version.
*/
#import "FontSubstitutesBox.h"
#import "../PDF/PDFFontSubstitutes.h"

static NSString * const kColFont      = @"font";
static NSString * const kColUse       = @"use";
static NSString * const kColInstalled = @"installed";

static NSString * const kAutomatic = @"Automatic";

@implementation FontSubstitutesBox

- (instancetype)initWithFrame:(NSRect)frame
{
    self = [super initWithFrame:frame];
    if (self == nil) return nil;

    [self setTitle:@"Fonts That Are Not in the Document"];
    [self setTitleFont:[NSFont systemFontOfSize:0]];
    [self _buildUI];
    [self reload];
    return self;
}

- (void)dealloc
{
    [_fontsTable setDataSource:nil];
    [_fontsTable setDelegate:nil];
    [_installedTable setDataSource:nil];
    [_installedTable setDelegate:nil];
}

/* ── UI construction ── */

- (NSTableView *)_addTableInFrame:(NSRect)frame columns:(NSArray *)columns
{
    NSScrollView *scrollView = [[NSScrollView alloc] initWithFrame:frame];
    [scrollView setHasVerticalScroller:YES];
    [scrollView setHasHorizontalScroller:NO];
    [scrollView setBorderType:NSBezelBorder];

    NSTableView *table = [[NSTableView alloc]
        initWithFrame:[[scrollView contentView] bounds]];
    [table setAllowsColumnReordering:NO];
    [table setAllowsMultipleSelection:NO];
    [table setAllowsEmptySelection:YES];
    [table setDrawsGrid:NO];

    for (NSArray *column in columns) {
        NSTableColumn *col = [[NSTableColumn alloc] initWithIdentifier:column[0]];
        [[col headerCell] setStringValue:column[1]];
        [col setWidth:[column[2] doubleValue]];
        [col setEditable:NO];
        [table addTableColumn:col];
    }
    [table setDataSource:self];
    [table setDelegate:self];
    [scrollView setDocumentView:table];
    [[self contentView] addSubview:scrollView];
    return table;
}

- (NSTextField *)_addLabel:(NSString *)text frame:(NSRect)frame
{
    NSTextField *label = [[NSTextField alloc] initWithFrame:frame];
    [label setStringValue:text];
    [label setEditable:NO];
    [label setSelectable:NO];
    [label setBezeled:NO];
    [label setDrawsBackground:NO];
    [[self contentView] addSubview:label];
    return label;
}

- (void)_buildUI
{
    NSSize  size    = [[self contentView] bounds].size;
    CGFloat listed  = 122.0;                        /* the list of the installed */
    CGFloat field   = 22.0 + listed + 8.0;
    CGFloat fonts   = field + 31.0;
    CGFloat columns = size.width - 26.0;            /* without the scroller */

    _fontsTable = [self
        _addTableInFrame:NSMakeRect(0, fonts, size.width, size.height - fonts)
                 columns:@[ @[ kColFont, @"Font", @(floor(columns * 0.52)) ],
                            @[ kColUse,  @"Use",  @(floor(columns * 0.48)) ] ]];

    [self _addLabel:@"Other font:" frame:NSMakeRect(0, field + 3, 70, 18)];
    _otherField = [[NSTextField alloc]
        initWithFrame:NSMakeRect(72, field + 1, size.width - 72 - 60, 21)];
    [_otherField setTarget:self];
    [_otherField setAction:@selector(_addFont:)];
    [[_otherField cell] setSendsActionOnEndEditing:NO];
    [[self contentView] addSubview:_otherField];

    NSButton *add = [[NSButton alloc]
        initWithFrame:NSMakeRect(size.width - 54, field, 54, 23)];
    [add setTitle:@"Add"];
    [add setTarget:self];
    [add setAction:@selector(_addFont:)];
    [[self contentView] addSubview:add];

    _installedTable = [self
        _addTableInFrame:NSMakeRect(0, 22, size.width, listed)
                 columns:@[ @[ kColInstalled, @"Installed Fonts", @(columns) ] ]];

    [self _addLabel:@"Applies to documents opened from now on."
              frame:NSMakeRect(0, 0, size.width, 18)];
}

/* ── Public ── */

- (void)reload
{
    NSDictionary *saved = [[NSUserDefaults standardUserDefaults]
                              dictionaryForKey:PDFFontSubstitutesKey];

    _chosen    = [NSMutableDictionary dictionary];
    _automatic = [NSMutableDictionary dictionary];
    _installed = PDFInstalledFontFamilies();
    _families  = [PDFSubstitutedFontFamilies() mutableCopy];

    if (saved != nil) [_chosen setDictionary:saved];

    NSMutableSet *known = [NSMutableSet set];
    for (NSString *family in _families) {
        NSString *substitute = PDFAutomaticFontSubstitute(family);
        NSString *key        = PDFFontSubstituteKeyForFamily(_chosen, family);
        if (substitute != nil) _automatic[family] = substitute;
        if (key != nil) [known addObject:key];
    }
    for (NSString *key in _chosen) {
        if (![known containsObject:key]) [_families addObject:key];
    }
    [_families sortUsingSelector:@selector(caseInsensitiveCompare:)];

    [_otherField setStringValue:@""];
    [_fontsTable reloadData];
    [_installedTable reloadData];
    [_fontsTable deselectAll:nil];
    [self _showSubstitute];
}

- (void)save
{
    NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
    NSDictionary   *saved    = [defaults dictionaryForKey:PDFFontSubstitutesKey];

    if ([_chosen isEqual:(saved != nil) ? saved : @{ }]) return;

    if ([_chosen count] > 0) {
        [defaults setObject:[_chosen copy] forKey:PDFFontSubstitutesKey];
    } else {
        [defaults removeObjectForKey:PDFFontSubstitutesKey];
    }
    PDFFontSubstitutesDidChange();
}

/* ── Actions ── */

- (void)_addFont:(id)sender
{
    NSString *name = [[_otherField stringValue]
        stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
    if ([name length] == 0) return;

    /* It may be there already, written in another way. */
    NSDictionary *rows = [NSDictionary dictionaryWithObjects:_families
                                                     forKeys:_families];
    NSString     *row  = PDFFontSubstituteKeyForFamily(rows, name);
    if (row == nil) {
        row = name;
        [_families addObject:row];
        [_families sortUsingSelector:@selector(caseInsensitiveCompare:)];
        [_fontsTable reloadData];
    }

    NSInteger index = (NSInteger)[_families indexOfObject:row];
    [_fontsTable selectRow:index byExtendingSelection:NO];
    [_fontsTable scrollRowToVisible:index];
    [_otherField setStringValue:@""];
}

/* ── Lists ── */

- (NSString *)_selectedFamily
{
    NSInteger row = [_fontsTable selectedRow];
    if (row < 0 || (NSUInteger)row >= [_families count]) return nil;
    return _families[(NSUInteger)row];
}

- (NSString *)_useOfFamily:(NSString *)family
{
    NSString *key = PDFFontSubstituteKeyForFamily(_chosen, family);
    if (key != nil) {
        id value = _chosen[key];
        return [value isKindOfClass:[NSArray class]]
             ? [value componentsJoinedByString:@", "] : [value description];
    }
    return _automatic[family] ?: kAutomatic;
}

/** Selects in the installed fonts the substitute of the font selected in the other. */
- (void)_showSubstitute
{
    NSString *family = [self _selectedFamily];
    NSInteger row    = -1;

    if (family != nil) {
        NSString *key = PDFFontSubstituteKeyForFamily(_chosen, family);
        row = 0;
        if (key != nil) {
            id value = _chosen[key];
            if ([value isKindOfClass:[NSArray class]]) value = [value firstObject];
            NSUInteger index = [_installed indexOfObject:value];
            row = (index == NSNotFound) ? -1 : (NSInteger)index + 1;
        }
    }

    _selecting = YES;
    if (row < 0) {
        [_installedTable deselectAll:nil];
    } else {
        [_installedTable selectRow:row byExtendingSelection:NO];
        [_installedTable scrollRowToVisible:row];
    }
    _selecting = NO;
}

- (NSInteger)numberOfRowsInTableView:(NSTableView *)table
{
    return (table == _fontsTable) ? (NSInteger)[_families count]
                                  : (NSInteger)[_installed count] + 1;
}

- (id)           tableView:(NSTableView *)table
 objectValueForTableColumn:(NSTableColumn *)col
                       row:(NSInteger)row
{
    if (table == _installedTable) {
        if (row == 0) return kAutomatic;
        return ((NSUInteger)row <= [_installed count])
             ? _installed[(NSUInteger)row - 1] : @"";
    }
    if (row < 0 || (NSUInteger)row >= [_families count]) return @"";

    NSString *family = _families[(NSUInteger)row];
    return [[col identifier] isEqual:kColFont] ? family
                                               : [self _useOfFamily:family];
}

/** The ones the user has chosen are in bold. */
- (void)tableView:(NSTableView *)table
  willDisplayCell:(id)cell
   forTableColumn:(NSTableColumn *)col
              row:(NSInteger)row
{
    BOOL bold = NO;

    if (table == _fontsTable && row >= 0 && (NSUInteger)row < [_families count]) {
        bold = PDFFontSubstituteKeyForFamily(_chosen, _families[(NSUInteger)row]) != nil;
    }
    [cell setFont:bold ? [NSFont boldSystemFontOfSize:0] : [NSFont systemFontOfSize:0]];
}

/** Without a font selected there is nothing to choose a substitute for. */
- (BOOL)tableView:(NSTableView *)table shouldSelectRow:(NSInteger)row
{
    return table == _fontsTable || _selecting || [self _selectedFamily] != nil;
}

- (void)tableViewSelectionDidChange:(NSNotification *)note
{
    if (_selecting) return;

    if ([note object] == _fontsTable) {
        [self _showSubstitute];
        return;
    }

    NSString *family = [self _selectedFamily];
    NSInteger row    = [_installedTable selectedRow];
    if (family == nil || row < 0) return;

    NSString *key = PDFFontSubstituteKeyForFamily(_chosen, family);
    if (row == 0) {
        if (key != nil) [_chosen removeObjectForKey:key];
    } else {
        _chosen[key ?: family] = _installed[(NSUInteger)row - 1];
    }
    [_fontsTable reloadData];
}

@end
