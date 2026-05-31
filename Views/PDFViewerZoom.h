/*
    Project: PDFViewer
    Copyright (C) 2026 Andres Morales

    This program is free software; you can redistribute it and/or modify
    it under the terms of the GNU General Public License as published by
    the Free Software Foundation; either version 2 of the License, or
    (at your option) any later version.
*/

/**
 * Shared zoom level definitions used by WindowController and PreferencesPanel.
 * Include this header wherever kZoomLevels or kZoomLevelCount is needed.
 */

#ifndef PDFVIEWER_ZOOM_H
#define PDFVIEWER_ZOOM_H

static const CGFloat  kZoomLevels[]   = { 0.50, 0.75, 1.00, 1.25, 1.50,
                                          1.75, 2.00, 2.25, 2.50 };
static const NSInteger kZoomLevelCount  = 9;
static const NSInteger kDefaultZoomIndex = 2;  /* 100% */

/* Special zoom mode tags used by the popup (values > kZoomLevelCount) */
typedef NS_ENUM(NSInteger, PDFZoomMode) {
    PDFZoomModeFixed      = 0,   /* one of kZoomLevels */
    PDFZoomModeFitWidth   = 100,
    PDFZoomModeFitPage    = 101,
};

#endif /* PDFVIEWER_ZOOM_H */
