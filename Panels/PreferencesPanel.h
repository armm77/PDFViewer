/*
    Project: PDFViewer
    Copyright (C) 2026 Andres Morales

    This program is free software; you can redistribute it and/or modify
    it under the terms of the GNU General Public License as published by
    the Free Software Foundation; either version 2 of the License, or
    (at your option) any later version.
*/
#import <AppKit/AppKit.h>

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
 *   PDFViewerDefaultZoom      (CGFloat)
 *   PDFPageCacheMaxCostBytes  (NSInteger, bytes)
 *
 * Outlets connected in Preferences.gorm:
 *   _zoomPopup      NSPopUpButton
 *   _cacheSlider    NSSlider
 *   _cacheSizeLabel NSTextField
 */
@interface PreferencesPanel : NSPanel
{
@private
    IBOutlet NSPopUpButton *_zoomPopup;
    IBOutlet NSSlider      *_cacheSlider;
    IBOutlet NSTextField   *_cacheSizeLabel;
}

- (IBAction)zoomDefaultChanged:(id)sender;
- (IBAction)cacheSizeChanged:(id)sender;
- (IBAction)applyPreferences:(id)sender;
- (IBAction)resetToDefaults:(id)sender;

@end
