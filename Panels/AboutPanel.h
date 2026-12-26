/*
    Project: PDFViewer
    Copyright (C) 2020-2026 Andres Morales

    This program is free software; you can redistribute it and/or modify
    it under the terms of the GNU General Public License as published by
    the Free Software Foundation; either version 2 of the License, or
    (at your option) any later version.
*/
#import <AppKit/AppKit.h>

/**
 * AboutPanel
 *
 * Displays application information.
 * Loaded from AboutPanel.gorm with owner = PDFViewerController.
 * The _aboutPanel outlet on PDFViewerController connects to this panel.
 * No singleton needed — lifetime managed by PDFViewerController.
 */
@interface AboutPanel : NSPanel
@end
