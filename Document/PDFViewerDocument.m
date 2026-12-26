/*
    Project: PDFViewer
    Copyright (C) 2020-2026 Andres Morales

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
#import <DesktopKit/NXTSavePanel.h>
#include <errno.h>
#include <stdio.h>
#include <string.h>
#include <sys/stat.h>

/** Path of a CUPS command, or nil when CUPS is not installed.
 *  lpstat only comes with CUPS, so it tells where the CUPS commands are:
 *  /usr/local/bin in FreeBSD, whose /usr/bin/lp and lpr are those of another
 *  print system, without page ranges; and /usr/bin in GNU/Linux. */
static NSString *
CUPSCommand(NSString *name)
{
    NSFileManager *fm = [NSFileManager defaultManager];
    for (NSString *dir in @[@"/usr/local/bin", @"/usr/bin"]) {
        if ([fm isExecutableFileAtPath:[dir stringByAppendingPathComponent:@"lpstat"]]) {
            NSString *path = [dir stringByAppendingPathComponent:name];
            return [fm isExecutableFileAtPath:path] ? path : nil;
        }
    }
    return nil;
}

/** YES when both paths lead to the same file, by whatever route. */
static BOOL
SameFile(NSString *a, NSString *b)
{
    struct stat sa, sb;
    if (stat([a fileSystemRepresentation], &sa) != 0 ||
        stat([b fileSystemRepresentation], &sb) != 0) {
        return NO;
    }
    return sa.st_dev == sb.st_dev && sa.st_ino == sb.st_ino;
}

@interface PDFViewerDocument ()
- (void)_showAndLoadWindow;
- (PDFDocument *)_openPath:(NSString *)path
                  password:(NSString *)password
                     title:(NSString *)alertTitle;
- (NSString *)_askPasswordForFile:(NSString *)path again:(BOOL)again;
- (NSString *)_cupsDefaultPrinter;
- (void)_buildPrintProgressPanelWithPrinter:(NSString *)printerName
                                  firstPage:(NSInteger)first
                                   lastPage:(NSInteger)last;
- (void)_sendToPrinter:(NSString *)printerName
              filePath:(NSString *)filePath
             firstPage:(NSInteger)first
              lastPage:(NSInteger)last;
@end

@implementation PDFViewerDocument

@synthesize pdfDocument = _pdfDocument;

- (void)makeWindowControllers
{
    WindowController *wc = [[WindowController alloc] initForDocument:self];
    [self addWindowController:wc];
}

/* The open flow calls -showWindows right after -makeWindowControllers. The
 * default implementation orders the window on-screen immediately, at the nib's
 * design frame — before it has been sized — which is what caused the visible
 * jump. Instead we defer the show by one run-loop cycle; -_showAndLoadWindow
 * then sizes the (still hidden) window and only then orders it front, so it
 * appears directly at its final/saved frame. We intentionally do NOT call
 * [super showWindows]. Running the load on the deferred cycle (rather than
 * synchronously here) also keeps the responder chain and text layout valid. */
- (void)showWindows
{
    [self performSelector:@selector(_showAndLoadWindow)
               withObject:nil
               afterDelay:0.0];
}

- (void)_showAndLoadWindow
{
    WindowController *wc = (WindowController *)[[self windowControllers] firstObject];
    [wc reloadDocument];   /* sizes + positions the window while it is hidden */
    [wc showWindow:self];  /* order it on-screen, already at the right frame */
}

- (NSString *)displayName
{
    NSString *name = [[self fileName] lastPathComponent];
    if (name == nil) return @"Untitled";
    if ([[name pathExtension] caseInsensitiveCompare:@"pdf"] == NSOrderedSame)
        return [name stringByDeletingPathExtension];
    return name;
}

/* As in NSDocument, but without its "Load failed" alert: -readFromFile:ofType:
 * has already said what happened, or the user has cancelled the password. */
- (id)initWithContentsOfFile:(NSString *)fileName ofType:(NSString *)type
{
    self = [self init];
    if (self == nil) return nil;

    [self setFileType:type];
    [self setFileName:fileName];
    return [self readFromFile:fileName ofType:type] ? self : nil;
}

- (BOOL)readFromFile:(NSString *)fileName ofType:(NSString *)type
{
    PDFDocument *doc = [self _openPath:fileName
                              password:nil
                                 title:@"Cannot Open PDF"];
    if (doc == nil) return NO;
    _pdfDocument = doc;
    return YES;
}

/** Opens a PDF, asking for its password as many times as needed. Returns nil
 *  after telling the user why it could not be opened, or when the user cancels. */
- (PDFDocument *)_openPath:(NSString *)path
                  password:(NSString *)password
                     title:(NSString *)alertTitle
{
    BOOL asked = NO;
    for (;;) {
        NSError     *error = nil;
        PDFDocument *doc   = [[PDFDocument alloc] initWithPath:path
                                                      password:password
                                                         error:&error];
        if (doc != nil) return doc;

        if (![[error domain] isEqualToString:PDFDocumentErrorDomain] ||
            [error code] != PDFDocumentErrorPasswordRequired) {
            NSRunAlertPanel(alertTitle, @"%@", @"OK", nil, nil,
                            [error localizedDescription]);
            return nil;
        }
        password = [self _askPasswordForFile:path again:asked];
        if (password == nil) return nil;
        asked = YES;
    }
}

- (NSString *)_askPasswordForFile:(NSString *)path again:(BOOL)again
{
    NSPanel *panel = [[NSPanel alloc]
        initWithContentRect:NSMakeRect(0, 0, 340, 116)
                  styleMask:NSTitledWindowMask
                    backing:NSBackingStoreBuffered
                      defer:NO];
    [panel setTitle:@"Password"];
    [panel setReleasedWhenClosed:NO];
    NSView *content = [panel contentView];

    NSTextField *label = [[NSTextField alloc]
        initWithFrame:NSMakeRect(16, 74, 308, 32)];
    [label setStringValue:[NSString stringWithFormat:again
        ? @"That is not the password of \"%@\". Try again:"
        : @"\"%@\" is protected. Type its password:", [path lastPathComponent]]];
    [label setEditable:NO];
    [label setSelectable:NO];
    [label setBezeled:NO];
    [label setDrawsBackground:NO];
    [content addSubview:label];

    _passwordField = [[NSSecureTextField alloc]
        initWithFrame:NSMakeRect(16, 46, 308, 22)];
    [content addSubview:_passwordField];

    NSButton *cancel = [[NSButton alloc] initWithFrame:NSMakeRect(156, 10, 80, 24)];
    [cancel setTitle:@"Cancel"];
    [cancel setBezelStyle:NSNeXTBezelStyle];
    [cancel setTarget:self];
    [cancel setAction:@selector(cancelPrint:)];      /* ends the modal session with 0 */
    [cancel setKeyEquivalent:@"\e"];
    [content addSubview:cancel];

    NSButton *open = [[NSButton alloc] initWithFrame:NSMakeRect(244, 10, 80, 24)];
    [open setTitle:@"Open"];
    [open setBezelStyle:NSNeXTBezelStyle];
    [open setTarget:self];
    [open setAction:@selector(confirmPrint:)];       /* ... and with 1 */
    [open setKeyEquivalent:@"\r"];
    [content addSubview:open];

    _passwordPanel = panel;
    [panel center];
    [panel makeKeyAndOrderFront:nil];
    [panel makeFirstResponder:_passwordField];
    NSInteger result   = [NSApp runModalForWindow:panel];
    [panel makeFirstResponder:nil];   /* commits what is being typed */
    NSString *password = [[_passwordField stringValue] copy];
    [panel orderOut:nil];
    _passwordField = nil;
    _passwordPanel = nil;

    return (result == 1) ? password : nil;
}

- (BOOL)writeToFile:(NSString *)fileName ofType:(NSString *)type
{
    NSFileManager *fm  = [NSFileManager defaultManager];
    NSString      *src = [self fileName];

    if (src == nil || SameFile(src, fileName)) return YES;

    /* Copy next to the destination and rename: the file that was there is only
     * replaced once the copy is complete. */
    NSString *temp = [[fileName stringByDeletingLastPathComponent]
        stringByAppendingPathComponent:
            [NSString stringWithFormat:@".%@.saving",
             [[NSProcessInfo processInfo] globallyUniqueString]]];
    NSError  *error  = nil;
    NSString *reason = nil;
    if (![fm copyItemAtPath:src toPath:temp error:&error]) {
        reason = [error localizedDescription];
        if (reason == nil) reason = @"The file could not be copied.";
    } else if (rename([temp fileSystemRepresentation],
                      [fileName fileSystemRepresentation]) != 0) {
        reason = [NSString stringWithUTF8String:strerror(errno)];
    }
    if (reason != nil) {
        [fm removeItemAtPath:temp error:NULL];
        NSRunAlertPanel(@"Cannot Save", @"%@", @"OK", nil, nil, reason);
        return NO;
    }
    return YES;
}

/* Use the NEXTSPACE file panel for "Save As", matching the desktop. The
 * actual write is done by -writeToFile:ofType: (which copies the PDF). */
- (void)saveDocumentAs:(id)sender
{
    NXTSavePanel *panel = [NXTSavePanel savePanel];
    [panel setTitle:@"Save As"];
    [panel setRequiredFileType:@"pdf"];

    NSString *current = [self fileName];
    NSString *dir     = (current != nil)
                      ? [current stringByDeletingLastPathComponent]
                      : NSHomeDirectory();
    NSString *name    = (current != nil)
                      ? [current lastPathComponent]
                      : @"Document.pdf";

    if ([panel runModalForDirectory:dir file:name] != NSOKButton) {
        return;
    }

    NSString *dest = [panel filename];
    if (dest == nil || [dest length] == 0) {
        return;
    }

    if ([self writeToFile:dest ofType:@"PDF Document"]) {
        [self setFileName:dest];
        [self setFileType:@"PDF Document"];

        /* From now on the document is the new file: what is printed and
         * remembered must be that one. */
        PDFDocument *doc = [[PDFDocument alloc] initWithPath:dest
                                                    password:[_pdfDocument password]
                                                       error:NULL];
        if (doc != nil) {
            _pdfDocument = doc;
            WindowController *wc =
                (WindowController *)[[self windowControllers] firstObject];
            [wc reloadDocument];
        }
    }
}

/* Reads the file again. It does not ask: here nothing can be changed, so there is
 * nothing to lose, and the window stays at the same page and zoom. */
- (IBAction)revertDocumentToSaved:(id)sender
{
    NSString *path = [self fileName];
    if (path == nil) return;

    PDFDocument *doc = [self _openPath:path
                              password:[_pdfDocument password]
                                 title:@"Cannot Revert"];
    if (doc == nil) return;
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

    if (sel_isEqual(action, @selector(revertDocumentToSaved:)))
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

    /* Load nib once; outlets are connected automatically */
    if (_printPanel == nil) {
        NSArray *objects = nil;
        [[NSBundle mainBundle] loadNibNamed:@"PrintPanel"
                                      owner:self
                            topLevelObjects:&objects];
        _printNibObjects = objects;   /* released with this document */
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
    [currentCell setWraps:NO];   /* the number must not go to a second line */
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
            if (lastIdx < 0) lastIdx = pageCount - 1;   /* left empty: to the end */
            if (firstIdx > lastIdx) {                   /* given the other way round */
                NSInteger first = firstIdx;
                firstIdx = lastIdx;
                lastIdx  = first;
            }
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

/** Cancels an in-progress lp job. */
- (IBAction)cancelPrintJob:(id)sender
{
    NSTask *task = _printTask;
    _printTask = nil;    /* tells _sendToPrinter: that it was cancelled */
    if (task != nil && [task isRunning]) {
        [task terminate];
    }
}

- (void)_buildPrintProgressPanelWithPrinter:(NSString *)printerName
                                  firstPage:(NSInteger)first
                                   lastPage:(NSInteger)last
{
    NSString *text = [NSString stringWithFormat:@"Sending pages %ld–%ld to %@…",
                      (long)first, (long)last, printerName];
    if (_printProgressPanel != nil) {
        [_printProgressLabel setStringValue:text];
        return;
    }

    NSPanel *panel = [[NSPanel alloc]
        initWithContentRect:NSMakeRect(0, 0, 320, 80)
                  styleMask:NSTitledWindowMask
                    backing:NSBackingStoreBuffered
                      defer:NO];
    [panel setTitle:@"Printing"];
    [panel setReleasedWhenClosed:NO];
    [panel center];

    NSView *content = [panel contentView];

    _printProgressLabel = [[NSTextField alloc]
        initWithFrame:NSMakeRect(16, 44, 288, 20)];
    [_printProgressLabel setStringValue:text];
    [_printProgressLabel setEditable:NO];
    [_printProgressLabel setBezeled:NO];
    [_printProgressLabel setDrawsBackground:NO];
    [content addSubview:_printProgressLabel];

    NSButton *cancelBtn = [[NSButton alloc]
        initWithFrame:NSMakeRect(220, 10, 84, 24)];
    [cancelBtn setTitle:@"Cancel"];
    [cancelBtn setBezelStyle:NSNeXTBezelStyle];
    [cancelBtn setTarget:self];
    [cancelBtn setAction:@selector(cancelPrintJob:)];
    [cancelBtn setKeyEquivalent:@"\e"];
    [content addSubview:cancelBtn];

    _printProgressPanel = panel;
}

- (void)_sendToPrinter:(NSString *)printerName
              filePath:(NSString *)filePath
             firstPage:(NSInteger)first
              lastPage:(NSInteger)last
{
    NSString *lp = CUPSCommand(@"lp");
    if (lp == nil) {
        NSRunAlertPanel(@"Print Error",
                        @"The printing commands of CUPS are not installed.",
                        @"OK", nil, nil);
        return;
    }

    [self _buildPrintProgressPanelWithPrinter:printerName
                                    firstPage:first
                                     lastPage:last];

    NSMutableArray *args = [NSMutableArray arrayWithObjects:
                            @"-d", printerName,
                            @"-n", @"1",
                            @"-o", [NSString stringWithFormat:@"page-ranges=%ld-%ld",
                                    (long)first, (long)last],
                            filePath,
                            nil];

    _printTask = [[NSTask alloc] init];
    [_printTask setLaunchPath:lp];
    [_printTask setArguments:args];

    NSPipe *errPipe = [NSPipe pipe];
    [_printTask setStandardError:errPipe];

    NSTask *task = _printTask;
    [task launch];

    /* The end of the task is watched from here: its notification is not
     * delivered while a modal panel is open, which would stay there for ever. */
    [_printProgressPanel center];
    [_printProgressPanel makeKeyAndOrderFront:nil];
    NSModalSession session = [NSApp beginModalSessionForWindow:_printProgressPanel];
    while (_printTask != nil && [task isRunning] &&
           [NSApp runModalSession:session] == NSRunContinuesResponse) {
        [[NSRunLoop currentRunLoop] runMode:NSModalPanelRunLoopMode
                                 beforeDate:[NSDate dateWithTimeIntervalSinceNow:0.05]];
    }
    [NSApp endModalSession:session];
    [_printProgressPanel orderOut:nil];

    if (_printTask == nil) return;   /* cancelled: see cancelPrintJob: */
    _printTask = nil;
    [task waitUntilExit];

    int status = [task terminationStatus];
    if (status != 0) {
        NSData   *errData = [[errPipe fileHandleForReading] readDataToEndOfFile];
        NSString *errMsg  = [[NSString alloc] initWithData:errData
                                                  encoding:NSUTF8StringEncoding];
        NSRunAlertPanel(@"Print Error", @"lp failed (exit %d):\n%@",
                        @"OK", nil, nil, status, errMsg);
    }
}

/** Queries CUPS for the system default printer name via lpstat -d.
 *  Returns nil when no default is set or lpstat is unavailable. */
- (NSString *)_cupsDefaultPrinter
{
    NSString *lpstat = CUPSCommand(@"lpstat");
    if (lpstat == nil) return nil;

    NSTask *task = [[NSTask alloc] init];
    NSPipe *pipe = [NSPipe pipe];
    [task setLaunchPath:lpstat];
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
