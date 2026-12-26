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
 * The keys that move through the document and change its zoom, the same in
 * Single Page and in Continuous. @a view is the one that received the event.
 * Returns NO when the key is not one of them.
 */
extern BOOL PDFViewerHandleKey(NSEvent *event, NSView *view);
