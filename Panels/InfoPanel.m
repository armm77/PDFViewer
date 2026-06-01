/*
    Project: PDFViewer
    Copyright (C) 2026 Andres Morales

    This program is free software; you can redistribute it and/or modify
    it under the terms of the GNU General Public License as published by
    the Free Software Foundation; either version 2 of the License, or
    (at your option) any later version.
*/
#import "InfoPanel.h"
#import "../Document/PDFViewerDocument.h"
#import "../PDF/PDFDocument.h"

/* ── Helpers ──────────────────────────────────────────────────────── */

static NSString *
FormatDate(NSDate *date)
{
    if (date == nil) {
        return @"—";
    }
    return [date descriptionWithCalendarFormat:@"%Y-%m-%d %H:%M"
                                      timeZone:nil
                                        locale:nil];
}

static NSString *
FormatFileSize(unsigned long long bytes)
{
    if (bytes < 1024ULL)
        return [NSString stringWithFormat:@"%llu bytes", bytes];
    if (bytes < 1024ULL * 1024ULL)
        return [NSString stringWithFormat:@"%.1f KB",
                (double)bytes / 1024.0];
    return [NSString stringWithFormat:@"%.1f MB",
            (double)bytes / (1024.0 * 1024.0)];
}

/**
 * Returns the PDFViewerDocument for the frontmost document window,
 * ignoring utility panels (InfoPanel, FindPanel, etc.) so the panel
 * doesn't accidentally query itself as the current document.
 */
static PDFViewerDocument *
FrontmostPDFDocument(void)
{
    /* Walk the ordered window list — first PDFViewerDocument wins. */
    for (NSWindow *win in [NSApp orderedWindows]) {
        if (![win isVisible]) {
            continue;
        }
        id delegate = [win windowController];
        if ([delegate respondsToSelector:@selector(document)]) {
            id doc = [delegate document];
            if ([doc isKindOfClass:[PDFViewerDocument class]]) {
                return (PDFViewerDocument *)doc;
            }
        }
    }

    /* Fallback: ask the shared document controller directly.
     * After the GORM migration the window's windowController link may not
     * resolve via orderedWindows, so this ensures Info/Fonts panels work. */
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

/* ── Implementation ───────────────────────────────────────────────── */

@implementation InfoPanel

- (void)awakeFromNib
{
    /*
     * awakeFromNib is called on the panel itself (InfoPanel instance)
     * because GORM sets the panel's class to InfoPanel and calls
     * awakeFromNib on each instantiated object in the nib.
     *
     * Register for notifications that indicate the active document
     * may have changed.
     */
    NSNotificationCenter *nc = [NSNotificationCenter defaultCenter];

    /* Fired when any window becomes main — covers switching documents. */
    [nc addObserver:self
           selector:@selector(_activeDocumentDidChange:)
               name:NSWindowDidBecomeMainNotification
             object:nil];

    /* Fired when a document is closed — clear fields if none left. */
    [nc addObserver:self
           selector:@selector(_activeDocumentDidChange:)
               name:NSWindowWillCloseNotification
             object:nil];

    [self refresh];
}

- (void)dealloc
{
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

/* ── Public ── */

- (void)refresh
{
    PDFViewerDocument *doc = FrontmostPDFDocument();
    PDFDocument       *pdf = [doc pdfDocument];

    if (pdf == nil) {
        [self _clearFields];
        return;
    }

    /* ── File section ── */
    NSString *path = [pdf filePath];
    NSString *name = [path lastPathComponent];
    [_fileNameField setStringValue:(name.length > 0 ? name : @"—")];

    NSDictionary *attrs =
        [[NSFileManager defaultManager] fileAttributesAtPath:path
                                                traverseLink:YES];
    unsigned long long size =
        [[attrs objectForKey:NSFileSize] unsignedLongLongValue];
    [_fileSizeField setStringValue:FormatFileSize(size)];

    /* ── Metadata section ── */
    NSString *title    = [pdf title];
    NSString *author   = [pdf author];
    NSString *subject  = [pdf subject];
    NSString *creator  = [pdf creator];
    NSString *producer = [pdf producer];

    [_titleField    setStringValue:(title.length    > 0 ? title    : @"—")];
    [_authorField   setStringValue:(author.length   > 0 ? author   : @"—")];
    [_subjectField  setStringValue:(subject.length  > 0 ? subject  : @"—")];
    [_creatorField  setStringValue:(creator.length  > 0 ? creator  : @"—")];
    [_producerField setStringValue:(producer.length > 0 ? producer : @"—")];

    [_creationDateField
        setStringValue:FormatDate([pdf creationDate])];
    [_modificationDateField
        setStringValue:FormatDate([pdf modificationDate])];

    /* ── Pages section ── */
    [_pageCountField
        setStringValue:[NSString stringWithFormat:@"%ld",
                        (long)[pdf pageCount]]];

    NSSize ps = [pdf pageSizeAtIndex:0];
    [_pageSizeField
        setStringValue:(ps.width > 0.0)
            ? [NSString stringWithFormat:@"%.0f × %.0f pt",
               ps.width, ps.height]
            : @"—"];
}

/* ── Private ── */

- (void)_activeDocumentDidChange:(NSNotification *)notification
{
    /*
     * Delay one run-loop cycle so the window ordering is settled
     * before we query the frontmost document.
     */
    [self performSelector:@selector(refresh)
               withObject:nil
               afterDelay:0.0];
}

- (void)_clearFields
{
    NSArray *fields = @[
        _fileNameField, _fileSizeField,
        _titleField, _authorField, _subjectField,
        _creatorField, _producerField,
        _creationDateField, _modificationDateField,
        _pageSizeField, _pageCountField
    ];
    for (NSTextField *f in fields) {
        [f setStringValue:@"—"];
    }
}

@end
