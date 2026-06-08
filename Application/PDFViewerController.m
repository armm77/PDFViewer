/*
    Project: PDFViewer
    Copyright (C) 2026 Andres Morales

    This program is free software; you can redistribute it and/or modify
    it under the terms of the GNU General Public License as published by
    the Free Software Foundation; either version 2 of the License, or
    (at your option) any later version.
*/
#import "PDFViewerController.h"
#import "../Document/WindowController.h"
#import "../Document/PDFViewerDocument.h"
#import "../PDF/PDFPageCache.h"
#import "../Panels/AboutPanel.h"
#import "../Panels/InfoPanel.h"
#import "../Panels/FontsInfoPanel.h"

@implementation PDFViewerController

/* ── NSDocumentController overrides ── */

/**
 * Returns the document class for a given type name.
 * This is how GNUstep maps a type string to an NSDocument subclass.
 */
- (Class)documentClassForType:(NSString *)typeName
{
    if ([typeName isEqualToString:@"PDF Document"]) {
        return [PDFViewerDocument class];
    }
    return [super documentClassForType:typeName];
}

- (NSString *)defaultType
{
    return @"PDF Document";
}

- (NSArray *)fileExtensionsFromType:(NSString *)typeName
{
    if ([typeName isEqualToString:@"PDF Document"]) {
        return @[@"pdf", @"PDF"];
    }
    return [super fileExtensionsFromType:typeName];
}

- (NSString *)typeFromFileExtension:(NSString *)extension
{
    if ([[extension lowercaseString] isEqualToString:@"pdf"]) {
        return @"PDF Document";
    }
    return [super typeFromFileExtension:extension];
}

/* ── NSApplicationDelegate ── */

- (void)applicationDidFinishLaunching:(NSNotification *)notification
{
    /* Pre-load printer list in background so NSPrintPanel opens faster */
    dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_LOW, 0), ^{
        [NSPrinter printerNames];
    });

    NSImage *icon = [NSImage imageNamed:@"PDFViewer.App"];
    if (icon != nil) {
        [NSApp setApplicationIconImage:icon];
    }

    NSDictionary *defaults = @{
        PDFPageCacheMaxCostDefaultsKey : @(128 * 1024 * 1024),
        PDFViewerDefaultZoomKey        : @(1.0),
        PDFViewerScaleModeKey          : @(PDFViewerScaleModePrintSize),
        PDFViewerRestoreLastPageKey    : @(YES),
        PDFViewerFirstTimeViewModeKey  : @(0),   /* 0 = Single Page */
    };
    [[NSUserDefaults standardUserDefaults] registerDefaults:defaults];
}

- (BOOL)applicationShouldOpenUntitledFile:(NSApplication *)sender
{
    return NO;
}

/* ── Panel actions ── */

- (IBAction)showAboutPanel:(id)sender
{
    if (_aboutPanel == nil) {
        /* App metadata lives in the bundle's merged Info dictionary
         * (Info-gnustep.plist), which gnustep-make builds from
         * PDFViewerInfo.plist at the project root — no separate resource
         * file to locate. */
        NSDictionary *info = [[NSBundle mainBundle] infoDictionary];
        if (info == nil) {
            NSLog(@"PDFViewerController: bundle info dictionary unavailable.");
            info = @{};
        }
        if (![NSBundle loadNibNamed:@"AboutPanel" owner:self]) {
            return;
        }
        NSString *release = info[@"ApplicationRelease"] ?: @"—";
        [_verField       setStringValue:[NSString stringWithFormat:@"Release %@", release]];
        [_copyrightField setStringValue:info[@"Copyright"] ?: @""];
        [_aboutPanel setReleasedWhenClosed:NO];
    }
    [_aboutPanel makeKeyAndOrderFront:sender];
}

- (IBAction)showInfoPanel:(id)sender
{
    if (_infoPanel == nil) {
        if (![NSBundle loadNibNamed:@"InfoPanel" owner:self]) {
            return;
        }
        [_infoPanel setReleasedWhenClosed:NO];
    }
    [_infoPanel makeKeyAndOrderFront:sender];
}

- (IBAction)showFontsInfoPanel:(id)sender
{
    FontsInfoPanel *panel = [FontsInfoPanel sharedPanel];
    [panel refresh];
    if (![panel isVisible]) {
        [panel center];
    }
    [panel makeKeyAndOrderFront:sender];
}

- (IBAction)showPreferences:(id)sender
{
    if (_preferencesPanel == nil) {
        if (![NSBundle loadNibNamed:@"Preferences" owner:self]) {
            return;
        }
        [_preferencesPanel setReleasedWhenClosed:NO];
    }
    [_preferencesPanel makeKeyAndOrderFront:sender];
}

/* ── Zoom/Find forwarding ────────────────────────────────────────────
 * GNUstep menus send actions to FirstResponder then up the chain.
 * WindowController is not always in that chain when a panel has focus.
 * PDFViewerController (app delegate) is always reachable — forward to
 * the key window's controller. */


- (WindowController *)_frontWindowController
{
    /* Prefer the key window's document controller first — this is the
     * document the user is actively interacting with.
     * Fall back to iterating all documents only when no key window exists
     * (e.g. a floating panel has focus). */
    NSWindow *keyWin = [NSApp keyWindow];
    if (keyWin != nil) {
        id wc = [keyWin windowController];
        if ([wc isKindOfClass:[WindowController class]]) {
            return (WindowController *)wc;
        }
    }

    /* Fallback: walk main window, then ordered windows */
    NSWindow *mainWin = [NSApp mainWindow];
    if (mainWin != nil && mainWin != keyWin) {
        id wc = [mainWin windowController];
        if ([wc isKindOfClass:[WindowController class]]) {
            return (WindowController *)wc;
        }
    }

    for (NSDocument *doc in [[NSDocumentController sharedDocumentController] documents]) {
        for (NSWindowController *wc in [doc windowControllers]) {
            if ([wc isKindOfClass:[WindowController class]]) {
                return (WindowController *)wc;
            }
        }
    }
    return nil;
}

- (IBAction)zoomIn:(id)sender     { [[self _frontWindowController] zoomIn:sender]; }
- (IBAction)zoomOut:(id)sender    { [[self _frontWindowController] zoomOut:sender]; }
- (IBAction)zoomReset:(id)sender  { [[self _frontWindowController] zoomReset:sender]; }
- (IBAction)zoomFitWidth:(id)sender { [[self _frontWindowController] zoomFitWidth:sender]; }
- (IBAction)zoomFitPage:(id)sender  { [[self _frontWindowController] zoomFitPage:sender]; }
- (IBAction)goBack:(id)sender     { [[self _frontWindowController] goBack:sender]; }
- (IBAction)goForward:(id)sender  { [[self _frontWindowController] goForward:sender]; }

- (IBAction)performFind:(id)sender    { [[self _frontWindowController] performFind:sender]; }
- (IBAction)findNext:(id)sender       { [[self _frontWindowController] findNext:sender]; }
- (IBAction)findPrevious:(id)sender   { [[self _frontWindowController] findPrevious:sender]; }

- (IBAction)showPrintPanel:(id)sender
{
    PDFViewerDocument *doc = (PDFViewerDocument *)[[self _frontWindowController] document];
    if (doc != nil) {
        [doc _runPrint];
    }
}

/**
 * Cmd-` — cycle through document windows in order.
 * Brings the next window to the front.
 */
- (IBAction)cycleWindows:(id)sender
{
    NSArray *docs = [self documents];
    if ([docs count] < 2) return;

    /* Find the index of the current front document */
    NSWindow *keyWin = [NSApp keyWindow];
    NSInteger currentIdx = -1;

    for (NSInteger i = 0; i < (NSInteger)[docs count]; i++) {
        NSDocument *doc = docs[(NSUInteger)i];
        for (NSWindowController *wc in [doc windowControllers]) {
            if ([wc window] == keyWin) {
                currentIdx = i;
                break;
            }
        }
        if (currentIdx >= 0) break;
    }

    NSInteger nextIdx = (currentIdx + 1) % (NSInteger)[docs count];
    NSDocument *nextDoc = docs[(NSUInteger)nextIdx];
    NSWindowController *wc = [[nextDoc windowControllers] firstObject];
    [[wc window] makeKeyAndOrderFront:sender];
}

@end
