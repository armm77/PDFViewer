/*
    Project: PDFViewer
    Copyright (C) 2020-2026 Andres Morales

    This program is free software; you can redistribute it and/or modify
    it under the terms of the GNU General Public License as published by
    the Free Software Foundation; either version 2 of the License, or
    (at your option) any later version.
*/
#import <AppKit/AppKit.h>

@class FontSubstitutesBox;

/**
 * PreferencesPanel
 *
 * Floating panel for user-configurable settings.
 * Loaded from Preferences.gorm with owner = PDFViewerController.
 * The _preferencesPanel outlet on PDFViewerController connects here.
 *
 * Controls are configured in -awakeFromNib once outlets are wired.
 *
 * Settings persisted via NSUserDefaults:
 *   PDFViewerScaleMode           (NSInteger, PDFViewerScaleMode)
 *   PDFViewerRestoreLastPage     (BOOL)
 *   PDFViewerFirstTimeViewMode   (NSInteger, 0=Single Page, 1=Continuous)
 *   PDFViewerFontSubstitutes     (NSDictionary, see PDFFontSubstitutes.h)
 *
 * Outlets connected in Preferences.gorm:
 *   _scaleModePopup         NSPopUpButton (items added in code)
 *   _restoreLastPageCheck   NSButton (checkbox)
 *   _firstTimeViewPopup     NSPopUpButton (items added in code: Single Page / Continuous)
 */
@interface PreferencesPanel : NSPanel
{
@private
    IBOutlet NSPopUpButton *_scaleModePopup;
    IBOutlet NSButton      *_restoreLastPageCheck;
    IBOutlet NSPopUpButton *_firstTimeViewPopup;

    /* Tracked independently — GNUstep's NSPopUpButton does not reliably
     * update indexOfSelectedItem after a programmatic selectItemAtIndex:. */
    NSInteger _scaleModeIndex;
    NSInteger _firstTimeViewIndex;

    FontSubstitutesBox *_fontsBox;   /* made in code, under those of the gorm */
}

- (IBAction)scaleModeChanged:(id)sender;
- (IBAction)restoreLastPageChanged:(id)sender;
- (IBAction)firstTimeViewModeChanged:(id)sender;
- (IBAction)applyPreferences:(id)sender;

@end
