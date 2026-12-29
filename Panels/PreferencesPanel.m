/*
    Project: PDFViewer
    Copyright (C) 2020-2026 Andres Morales

    This program is free software; you can redistribute it and/or modify
    it under the terms of the GNU General Public License as published by
    the Free Software Foundation; either version 2 of the License, or
    (at your option) any later version.
*/
#import "PreferencesPanel.h"
#import "FontSubstitutesBox.h"
#import "../PDF/PDFPageCache.h"

/* Popup item titles (kept identical between populate and read). */
static NSString *const kScalePixelTitle = @"1 point = 1 pixel";
static NSString *const kScalePrintTitle = @"Size on screen = printout";

@implementation PreferencesPanel

- (void)awakeFromNib
{
    /* Called by GORM after all outlets are connected. */
    [self _addFontsBox];
    [self _loadCurrentValues];
}

/** Closed without OK, the panel forgets the fonts chosen in it. */
- (void)makeKeyAndOrderFront:(id)sender
{
    if (![self isVisible]) [_fontsBox reload];
    [super makeKeyAndOrderFront:sender];
}

/* ── Actions ── */

/* The settings below are previewed in the controls and committed on Apply. */

- (IBAction)scaleModeChanged:(id)sender
{
    /* Record the choice now; indexOfSelectedItem is unreliable at Apply time. */
    NSString *title = [_scaleModePopup titleOfSelectedItem];
    _scaleModeIndex = ([title isEqualToString:kScalePixelTitle])
                    ? PDFViewerScaleModePixel
                    : PDFViewerScaleModePrintSize;
}

- (IBAction)restoreLastPageChanged:(id)sender
{
    /* Preview only — saved on Apply. */
}

- (IBAction)firstTimeViewModeChanged:(id)sender
{
    /* Record the choice now; indexOfSelectedItem is unreliable at Apply time. */
    NSString *title = [_firstTimeViewPopup titleOfSelectedItem];
    _firstTimeViewIndex = ([title isEqualToString:@"Continuous"]) ? 1 : 0;
}

- (IBAction)applyPreferences:(id)sender
{
    NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];

    /* ── 100% scale interpretation ── */
    [defaults setInteger:_scaleModeIndex forKey:PDFViewerScaleModeKey];

    /* ── Restore last viewed page (checkbox) ── */
    if (_restoreLastPageCheck != nil) {
        BOOL restore = ([_restoreLastPageCheck state] == NSOnState);
        [defaults setBool:restore forKey:PDFViewerRestoreLastPageKey];
    }

    /* ── First-time view mode (0 = Single Page, 1 = Continuous) ── */
    [defaults setInteger:_firstTimeViewIndex forKey:PDFViewerFirstTimeViewModeKey];

    /* ── Substitutes of the fonts that are not in the document ── */
    [_fontsBox save];

    [defaults synchronize];

    /* Let open windows re-render at the new 100% calibration. */
    [[NSNotificationCenter defaultCenter]
        postNotificationName:PDFViewerPreferencesDidChangeNotification
                      object:nil];

    [self close];
}

/* ── Private ── */

/** Makes room under what Preferences.gorm has for the box of the fonts. The button
 *  stays at the bottom, in the corner. */
- (void)_addFontsBox
{
    if (_fontsBox != nil) return;

    const CGFloat wider = 52.0, taller = 380.0, gap = 6.0;

    NSView *content = [self contentView];
    NSSize  size    = [content frame].size;
    NSRect  box     = NSZeroRect;
    CGFloat bottom  = 0.0;

    [content setAutoresizesSubviews:NO];
    [self setContentSize:NSMakeSize(size.width + wider, size.height + taller)];
    for (NSView *view in [[content subviews] copy]) {
        NSRect frame = [view frame];
        if ([view isKindOfClass:[NSButton class]]) {
            frame.origin.x += wider;
            bottom = NSMaxY(frame) + gap;
        } else {
            frame.origin.y   += taller;
            frame.size.width += wider;
            box = frame;
        }
        [view setFrame:frame];

        /* The popups are as wide as the lists below. */
        if ([view isKindOfClass:[NSBox class]]) {
            NSView *inside = [(NSBox *)view contentView];
            for (NSView *control in [inside subviews]) {
                if (![control isKindOfClass:[NSPopUpButton class]]) continue;
                NSRect popup = [control frame];
                popup.size.width = NSMaxX([inside bounds]) - 5.0 - NSMinX(popup);
                [control setFrame:popup];
            }
        }
    }
    [content setAutoresizesSubviews:YES];

    _fontsBox = [[FontSubstitutesBox alloc]
        initWithFrame:NSMakeRect(NSMinX(box), bottom, NSWidth(box),
                                 NSMinY(box) - gap - bottom)];
    [content addSubview:_fontsBox];
}

- (void)_loadCurrentValues
{
    NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];

    /* ── 100% scale interpretation ── */
    if (_scaleModePopup != nil) {
        [_scaleModePopup removeAllItems];
        [_scaleModePopup addItemWithTitle:kScalePixelTitle];   /* index 0 = pixel     */
        [_scaleModePopup addItemWithTitle:kScalePrintTitle];   /* index 1 = printout  */
        NSInteger mode = [defaults integerForKey:PDFViewerScaleModeKey];
        if (mode < 0 || mode > 1) mode = PDFViewerScaleModePrintSize;
        [_scaleModePopup selectItemAtIndex:mode];
        _scaleModeIndex = mode;
    }

    /* ── Restore last viewed page ── */
    if (_restoreLastPageCheck != nil) {
        BOOL restore = [defaults boolForKey:PDFViewerRestoreLastPageKey];
        [_restoreLastPageCheck setState:(restore ? NSOnState : NSOffState)];
    }

    /* ── First-time view mode popup ── */
    if (_firstTimeViewPopup != nil) {
        [_firstTimeViewPopup removeAllItems];
        [_firstTimeViewPopup addItemWithTitle:@"Single Page"];
        [_firstTimeViewPopup addItemWithTitle:@"Continuous"];
        NSInteger viewIdx = [defaults integerForKey:PDFViewerFirstTimeViewModeKey];
        if (viewIdx < 0 || viewIdx > 1) viewIdx = 0;
        [_firstTimeViewPopup selectItemAtIndex:viewIdx];
        _firstTimeViewIndex = viewIdx;   /* keep our tracked value in sync */
    }
}

@end
