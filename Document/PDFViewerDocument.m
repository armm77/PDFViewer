/*
    Project: PDFViewer
    Copyright (C) 2026 Andres Morales

    This program is free software; you can redistribute it and/or modify
    it under the terms of the GNU General Public License as published by
    the Free Software Foundation; either version 2 of the License, or
    (at your option) any later version.
*/
#import "PDFViewerDocument.h"
#import "WindowController.h"
#import "../PDF/PDFDocument.h"
#import "../PDF/PDFPageCache.h"
#import <Foundation/NSTask.h>

@interface PDFViewerDocument ()
- (void)_showAndLoadWindow;
- (NSString *)_cupsDefaultPrinter;
- (void)_sendToPrinter:(NSString *)printerName
              filePath:(NSString *)filePath
             firstPage:(NSInteger)first
              lastPage:(NSInteger)last;
@end

@implementation PDFViewerDocument

@synthesize pdfDocument = _pdfDocument;

/* ═══════════════════════════════════════════════════════
   NSDocument overrides
   ═══════════════════════════════════════════════════════ */

- (void)makeWindowControllers
{
    WindowController *wc = [[WindowController alloc] initForDocument:self];
    [self addWindowController:wc];

    /* Defer showWindow: — calling it directly here corrupts the GNUstep
       call stack on return from makeWindowControllers. */
    [self performSelector:@selector(_showAndLoadWindow)
               withObject:nil
               afterDelay:0.0];
}

- (void)_showAndLoadWindow
{
    WindowController *wc = (WindowController *)[[self windowControllers] firstObject];
    [wc showWindow:self];
    [wc reloadDocument];
}

- (NSString *)displayName
{
    NSString *name = [[self fileName] lastPathComponent];
    if (name == nil) return @"Untitled";
    if ([[name pathExtension] caseInsensitiveCompare:@"pdf"] == NSOrderedSame)
        return [name stringByDeletingPathExtension];
    return name;
}

- (BOOL)readFromFile:(NSString *)fileName ofType:(NSString *)type
{
    NSError     *error = nil;
    PDFDocument *doc   = [[PDFDocument alloc] initWithPath:fileName error:&error];
    if (doc == nil) {
        NSRunAlertPanel(@"Cannot Open PDF",
                        [error localizedDescription],
                        @"OK", nil, nil);
        return NO;
    }
    _pdfDocument = doc;
    return YES;
}

- (BOOL)writeToFile:(NSString *)fileName ofType:(NSString *)type
{
    NSFileManager *fm  = [NSFileManager defaultManager];
    NSString      *src = [self fileName];

    if (src == nil || [src isEqualToString:fileName]) return YES;

    NSError *error = nil;
    if ([fm fileExistsAtPath:fileName]) {
        if (![fm removeItemAtPath:fileName error:&error]) {
            NSRunAlertPanel(@"Cannot Save",
                            [error localizedDescription],
                            @"OK", nil, nil);
            return NO;
        }
    }
    if (![fm copyItemAtPath:src toPath:fileName error:&error]) {
        NSRunAlertPanel(@"Cannot Save",
                        [error localizedDescription],
                        @"OK", nil, nil);
        return NO;
    }
    return YES;
}

- (IBAction)revertDocumentToSaved:(id)sender
{
    NSString *path = [self fileName];
    if (path == nil) return;

    NSInteger choice = NSRunAlertPanel(
        @"Revert to Saved",
        [NSString stringWithFormat:
            @"Do you want to revert \"%@\" to its last saved version?\n"
             "Your changes will be lost.", [self displayName]],
        @"Revert", @"Cancel", nil);

    if (choice != NSAlertDefaultReturn) return;

    [[PDFPageCache sharedCache] invalidateEntriesForDocumentPath:path];

    NSError     *error = nil;
    PDFDocument *doc   = [[PDFDocument alloc] initWithPath:path error:&error];
    if (doc == nil) {
        NSRunAlertPanel(@"Cannot Revert",
                        [error localizedDescription],
                        @"OK", nil, nil);
        return;
    }
    _pdfDocument = doc;

    WindowController *wc = (WindowController *)[[self windowControllers] firstObject];
    [wc reloadDocument];
}

/* ═══════════════════════════════════════════════════════
   Menu validation
   ═══════════════════════════════════════════════════════ */

- (BOOL)validateMenuItem:(NSMenuItem *)menuItem
{
    SEL action = [menuItem action];

    if (action == @selector(revertDocumentToSaved:))
        return ([self fileName] != nil);

    return [super validateMenuItem:menuItem];
}

/* ═══════════════════════════════════════════════════════
   Print panel
   ═══════════════════════════════════════════════════════ */

/**
 * Called by PDFViewerController when the user chooses File → Print.
 * Loads PrintPanel.gorm on first call, populates controls, runs modal.
 */
- (void)_runPrint
{
    if (_pdfDocument == nil) return;

    NSString  *filePath  = [_pdfDocument filePath];
    NSInteger  pageCount = [_pdfDocument pageCount];

    if (filePath == nil || pageCount == 0) return;

    /* Current page from the active window controller */
    NSInteger currentPage = 0;
    for (NSWindowController *wc in [self windowControllers]) {
        if ([wc isKindOfClass:[WindowController class]]) {
            currentPage = [(WindowController *)wc currentPageIndex];
            break;
        }
    }

    /* Save state for radioChanged: */
    _currentPage = currentPage;
    _pageCount   = pageCount;

    /* Load nib once; outlets are connected automatically */
    if (_printPanel == nil) {
        [NSBundle loadNibNamed:@"PrintPanel" owner:self];
    }

    if (_printPanel == nil) {
        NSLog(@"[PDFViewerDocument] _runPrint: PrintPanel.gorm failed to load");
        return;
    }

    /* ── Populate radio matrix (tag 0=All, 1=Current, 2=Range) ── */
    [_radioMatrix selectCellWithTag:0];
    [_fromField setEnabled:NO];
    [_toField   setEnabled:NO];

    NSButtonCell *currentCell = [_radioMatrix cellWithTag:1];
    [currentCell setTitle:[NSString stringWithFormat:@"Current page (%ld)",
                           (long)(currentPage + 1)]];
    [_fromField setIntegerValue:currentPage + 1];
    [_toField   setIntegerValue:pageCount];

    /* ── Populate printer popup ── */
    [_printerPopup removeAllItems];
    NSArray *printers = [NSPrinter printerNames];
    if ([printers count] == 0) {
        NSRunAlertPanel(@"No Printers",
                        @"No printers are configured in CUPS.",
                        @"OK", nil, nil);
        return;
    }
    for (NSString *name in printers) {
        [_printerPopup addItemWithTitle:name];
    }

    /* Read default printer via lpstat -d — NSPrintInfo does not reflect
       the CUPS default correctly on GNUstep. */
    NSString *defaultPrinter = [self _cupsDefaultPrinter];
    if (defaultPrinter.length > 0 &&
        [_printerPopup indexOfItemWithTitle:defaultPrinter] >= 0) {
        [_printerPopup selectItemWithTitle:defaultPrinter];
    } else {
        [_printerPopup selectItemAtIndex:0];
    }

    /* ── Run modal ── */
    [_printPanel center];
    [_printPanel makeKeyAndOrderFront:nil];
    NSInteger result = [NSApp runModalForWindow:_printPanel];
    [_printPanel orderOut:nil];

    if (result != 1) return;   /* cancelled */

    /* ── Page range from radio matrix ── */
    NSInteger tag = [[_radioMatrix selectedCell] tag];
    NSInteger firstIdx, lastIdx;

    switch (tag) {
        case 1:   /* Current page */
            firstIdx = currentPage;
            lastIdx  = currentPage;
            break;
        case 2:   /* Range */
            firstIdx = [_fromField integerValue] - 1;
            lastIdx  = [_toField   integerValue] - 1;
            break;
        default:  /* All pages */
            firstIdx = 0;
            lastIdx  = pageCount - 1;
            break;
    }
    firstIdx = MAX(0, MIN(firstIdx, pageCount - 1));
    lastIdx  = MAX(firstIdx, MIN(lastIdx, pageCount - 1));

    [self _sendToPrinter:[_printerPopup titleOfSelectedItem]
               filePath:filePath
              firstPage:firstIdx + 1
               lastPage:lastIdx  + 1];
}

/** Enables/disables the range fields when the user clicks a radio button. */
- (IBAction)radioChanged:(id)sender
{
    NSInteger tag = [[_radioMatrix selectedCell] tag];
    BOOL rangeSelected = (tag == 2);
    [_fromField setEnabled:rangeSelected];
    [_toField   setEnabled:rangeSelected];
    if (rangeSelected) {
        [_printPanel makeFirstResponder:_fromField];
    }
}

/** Wired to the Print button in PrintPanel.gorm. */
- (IBAction)confirmPrint:(id)sender
{
    [NSApp stopModalWithCode:1];
}

/** Wired to the Cancel button in PrintPanel.gorm. */
- (IBAction)cancelPrint:(id)sender
{
    [NSApp stopModalWithCode:0];
}

/** Wired to the printer NSPopUpButton — reserved for future use. */
- (IBAction)printerChanged:(id)sender
{
}

/* ═══════════════════════════════════════════════════════
   Private helpers
   ═══════════════════════════════════════════════════════ */

- (void)_sendToPrinter:(NSString *)printerName
              filePath:(NSString *)filePath
             firstPage:(NSInteger)first
              lastPage:(NSInteger)last
{
    NSMutableArray *args = [NSMutableArray arrayWithObjects:
                            @"-P", printerName,
                            @"-#", @"1",
                            @"-o", [NSString stringWithFormat:@"page-ranges=%ld-%ld",
                                    (long)first, (long)last],
                            filePath,
                            nil];

    NSTask *task = [[NSTask alloc] init];
    [task setLaunchPath:@"/usr/bin/lpr"];
    [task setArguments:args];

    NSPipe *errPipe = [NSPipe pipe];
    [task setStandardError:errPipe];

    NSLog(@"[PDFViewerDocument] lpr -P %@ pages %ld-%ld %@",
          printerName, (long)first, (long)last, filePath);

    [task launch];
    [task waitUntilExit];

    int status = [task terminationStatus];
    if (status != 0) {
        NSData   *errData = [[errPipe fileHandleForReading] readDataToEndOfFile];
        NSString *errMsg  = [[NSString alloc] initWithData:errData
                                                  encoding:NSUTF8StringEncoding];
        NSRunAlertPanel(@"Print Error",
                        [NSString stringWithFormat:@"lpr failed (exit %d):\n%@",
                         status, errMsg],
                        @"OK", nil, nil);
    }
}

/** Queries CUPS for the system default printer name via lpstat -d.
 *  Returns nil when no default is set or lpstat is unavailable. */
- (NSString *)_cupsDefaultPrinter
{
    NSTask *task = [[NSTask alloc] init];
    NSPipe *pipe = [NSPipe pipe];
    [task setLaunchPath:@"/usr/bin/lpstat"];
    [task setArguments:@[@"-d"]];
    [task setStandardOutput:pipe];
    [task setStandardError:[NSPipe pipe]];
    [task launch];
    [task waitUntilExit];

    NSData   *data = [[pipe fileHandleForReading] readDataToEndOfFile];
    NSString *out  = [[NSString alloc] initWithData:data
                                           encoding:NSUTF8StringEncoding];
    /* Expected output: "system default destination: <name>\n" */
    NSRange colon = [out rangeOfString:@": "];
    if (colon.location == NSNotFound) return nil;

    return [[out substringFromIndex:NSMaxRange(colon)]
            stringByTrimmingCharactersInSet:
            [NSCharacterSet whitespaceAndNewlineCharacterSet]];
}

- (void)dealloc
{
    if (_pdfDocument != nil) {
        [[PDFPageCache sharedCache]
            invalidateEntriesForDocumentPath:[_pdfDocument filePath]];
    }
}

@end
