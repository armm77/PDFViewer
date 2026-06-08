/*
    Project: PDFViewer
    Copyright (C) 2026 Andres Morales

    This program is free software; you can redistribute it and/or modify
    it under the terms of the GNU General Public License as published by
    the Free Software Foundation; either version 2 of the License, or
    (at your option) any later version.
*/
#import "PreferencesPanel.h"
#import "../PDF/PDFPageCache.h"

/* Popup item titles (kept identical between populate and read). */
static NSString *const kScalePixelTitle = @"1 point = 1 pixel";
static NSString *const kScalePrintTitle = @"Size on screen = printout";

@implementation PreferencesPanel

- (void)awakeFromNib
{
    /* Called by GORM after all outlets are connected. */
    [self _loadCurrentValues];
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

    [defaults synchronize];

    /* Let open windows re-render at the new 100% calibration. */
    [[NSNotificationCenter defaultCenter]
        postNotificationName:PDFViewerPreferencesDidChangeNotification
                      object:nil];

    [self close];
}

- (IBAction)resetToDefaults:(id)sender
{
    NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
    [defaults setInteger:PDFViewerScaleModePrintSize forKey:PDFViewerScaleModeKey];
    [defaults setBool:YES forKey:PDFViewerRestoreLastPageKey];
    [defaults setInteger:0 forKey:PDFViewerFirstTimeViewModeKey];
    [defaults synchronize];
    [[NSNotificationCenter defaultCenter]
        postNotificationName:PDFViewerPreferencesDidChangeNotification
                      object:nil];
    [self _loadCurrentValues];
}

/* ── Private ── */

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
