/*
    Project: PDFViewer
    Copyright (C) 2020-2026 Andres Morales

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

#import <DesktopKit/NXTOpenPanel.h>

@implementation PDFViewerController

/* The default values are registered here, before anything else runs: a file
 * given at launch (a double click in Workspace) is opened before
 * -applicationDidFinishLaunching:, and it needs them already. */
+ (void)initialize
{
    if (self != [PDFViewerController class]) return;

    [[NSUserDefaults standardUserDefaults] registerDefaults:@{
        PDFPageCacheMaxCostDefaultsKey : @(128 * 1024 * 1024),
        PDFViewerScaleModeKey          : @(PDFViewerScaleModePrintSize),
        PDFViewerRestoreLastPageKey    : @(YES),
        PDFViewerFirstTimeViewModeKey  : @(0),   /* 0 = Single Page */
    }];
}

/* There is only one: the menu, on being loaded from PDFViewer.gorm, asks for
 * another, which would know nothing of the open documents. */
- (instancetype)init
{
    static PDFViewerController *only = nil;
    if (only != nil) return only;

    self = [super init];
    only = self;
    return self;
}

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

/* Use the NEXTSPACE file panel for opening, matching the desktop's look. */
- (void)openDocument:(id)sender
{
    NXTOpenPanel *panel = [NXTOpenPanel openPanel];
    [panel setTitle:@"Open"];
    [panel setCanChooseFiles:YES];
    [panel setCanChooseDirectories:NO];
    [panel setAllowsMultipleSelection:YES];

    if ([panel runModalForTypes:@[@"pdf", @"PDF"]] != NSOKButton) {
        return;
    }

    for (NSString *path in [panel filenames]) {
        [self openDocumentWithContentsOfFile:path display:YES];
    }
}

/* Some submenus of PDFViewer.gorm (Info and Open Recent) were saved without the
 * action every submenu has, and GNUstep draws an item without one disabled. */
static void EnableSubmenus(NSMenu *menu)
{
    for (NSMenuItem *item in [menu itemArray]) {
        if (![item hasSubmenu]) continue;
        if ([item action] == NULL) [item setAction:@selector(submenuAction:)];
        EnableSubmenus([item submenu]);
    }
}

- (void)applicationDidFinishLaunching:(NSNotification *)notification
{
    EnableSubmenus([NSApp mainMenu]);

    /* Pre-load printer list in background so NSPrintPanel opens faster */
    dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_LOW, 0), ^{
        [NSPrinter printerNames];
    });

    NSImage *icon = [NSImage imageNamed:@"PDFViewer.App"];
    if (icon != nil) {
        [NSApp setApplicationIconImage:icon];
    }
}

/* Files opened from Workspace. Without this method GNUstep opens them itself
 * and, when it cannot, shows an empty alert; PDFViewerDocument has already told
 * the user what happened, or they have cancelled the password. */
- (BOOL)application:(NSApplication *)sender openFile:(NSString *)path
{
    if ([self openDocumentWithContentsOfFile:path display:YES] == nil) return NO;
    [NSApp activateIgnoringOtherApps:YES];
    return YES;
}

- (BOOL)applicationShouldOpenUntitledFile:(NSApplication *)sender
{
    return NO;
}

- (IBAction)showAboutPanel:(id)sender
{
    if (_aboutPanel == nil) {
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

/** The window of the document in use: the key window or the main one and, when
 *  they are panels, the document window in front of the others. */
- (WindowController *)_frontWindowController
{
    NSMutableArray *windows = [NSMutableArray array];
    if ([NSApp keyWindow]  != nil) [windows addObject:[NSApp keyWindow]];
    if ([NSApp mainWindow] != nil) [windows addObject:[NSApp mainWindow]];
    [windows addObjectsFromArray:[NSApp orderedWindows]];

    for (NSWindow *window in windows) {
        id controller = [window windowController];
        if ([window isVisible] &&
            [controller isKindOfClass:[WindowController class]]) {
            return (WindowController *)controller;
        }
    }

    /* None in view: they may be miniaturized. */
    NSDocument *document = [[self documents] lastObject];
    return (WindowController *)[[document windowControllers] firstObject];
}

+ (PDFViewerDocument *)frontDocument
{
    PDFViewerController *controller = [self sharedDocumentController];
    return (PDFViewerDocument *)[[controller _frontWindowController] document];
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
    [[PDFViewerController frontDocument] _runPrint];
}

/**
 * Windows → Next Window: cycle through document windows in order.
 * Brings the next window to the front.
 */
- (IBAction)cycleWindows:(id)sender
{
    NSArray *docs = [self documents];
    if ([docs count] < 2) return;

    /* From the document in front and not the key window, which may be a panel. */
    NSUInteger  current = [docs indexOfObjectIdenticalTo:[PDFViewerController frontDocument]];
    NSUInteger  next    = (current == NSNotFound) ? 0 : (current + 1) % [docs count];
    NSDocument *nextDoc = docs[next];
    NSWindowController *wc = [[nextDoc windowControllers] firstObject];
    [[wc window] makeKeyAndOrderFront:sender];
}

- (BOOL)validateMenuItem:(NSMenuItem *)menuItem
{
    SEL action = [menuItem action];

    if (sel_isEqual(action, @selector(cycleWindows:))) {
        return ([[self documents] count] > 1);
    }

    /* What is passed on to the window of the document depends on it. */
    if ([WindowController instancesRespondToSelector:action]) {
        WindowController *front = [self _frontWindowController];
        return (front != nil && [front validateMenuItem:menuItem]);
    }

    return [super validateMenuItem:menuItem];
}

@end
