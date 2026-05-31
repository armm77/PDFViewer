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
#import "../Views/PDFViewerZoom.h"


static const NSInteger kCacheSliderMin =   32;
static const NSInteger kCacheSliderMax = 1024;

static const NSInteger  kCacheDefaultMB      = 128;

@implementation PreferencesPanel

- (void)awakeFromNib
{
    /*
     * Called by GORM after all outlets (_zoomPopup, _cacheSlider,
     * _cacheSizeLabel) are connected. Safe to configure controls here.
     */
    [self _loadCurrentValues];
}

/* ── Actions ── */

- (IBAction)zoomDefaultChanged:(id)sender
{
    /* Preview only — saved on Apply. */
}

- (IBAction)cacheSizeChanged:(id)sender
{
    NSInteger mb = (NSInteger)[_cacheSlider intValue];
    [_cacheSizeLabel setStringValue:
        [NSString stringWithFormat:@"%ld MB", (long)mb]];
}

- (IBAction)applyPreferences:(id)sender
{
    NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];

    NSInteger zoomIdx = [_zoomPopup indexOfSelectedItem];
    if (zoomIdx >= 0 && zoomIdx < kZoomLevelCount) {
        [defaults setFloat:(float)kZoomLevels[zoomIdx] forKey:PDFViewerDefaultZoomKey];
    }

    NSInteger mb    = (NSInteger)[_cacheSlider intValue];
    NSInteger bytes = mb * 1024 * 1024;
    [defaults setInteger:bytes forKey:PDFPageCacheMaxCostDefaultsKey];
    [defaults synchronize];
    [[PDFPageCache sharedCache] reloadCostLimitFromDefaults];

    [self close];
}

- (IBAction)resetToDefaults:(id)sender
{
    NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
    [defaults setFloat:1.0 forKey:PDFViewerDefaultZoomKey];
    [defaults setInteger:kCacheDefaultMB * 1024 * 1024 forKey:PDFPageCacheMaxCostDefaultsKey];
    [defaults synchronize];
    [[PDFPageCache sharedCache] reloadCostLimitFromDefaults];
    [self _loadCurrentValues];
}

/* ── Private ── */

- (void)_loadCurrentValues
{
    if (_zoomPopup == nil || _cacheSlider == nil) {
        return;
    }

    NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];

    [_zoomPopup removeAllItems];
    for (NSInteger i = 0; i < kZoomLevelCount; i++) {
        [_zoomPopup addItemWithTitle:
            [NSString stringWithFormat:@"%.0f %%",
             kZoomLevels[i] * 100.0]];
    }

    CGFloat savedZoom = [defaults floatForKey:PDFViewerDefaultZoomKey];
    for (NSInteger i = 0; i < kZoomLevelCount; i++) {
        if (fabs(kZoomLevels[i] - savedZoom) < 0.001) {
            [_zoomPopup selectItemAtIndex:i];
            break;
        }
    }

    [_cacheSlider setMinValue:(double)kCacheSliderMin];
    [_cacheSlider setMaxValue:(double)kCacheSliderMax];

    NSInteger savedBytes = [defaults integerForKey:PDFPageCacheMaxCostDefaultsKey];
    NSInteger savedMB    = savedBytes / (1024 * 1024);
    if (savedMB < kCacheSliderMin) savedMB = kCacheSliderMin;
    if (savedMB > kCacheSliderMax) savedMB = kCacheSliderMax;

    [_cacheSlider setIntValue:(int)savedMB];
    [_cacheSizeLabel setStringValue:
        [NSString stringWithFormat:@"%ld MB", (long)savedMB]];
}

@end
