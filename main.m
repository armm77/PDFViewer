/*
    Project: PDFViewer
    Copyright (C) 2026 Andres Morales

    This program is free software; you can redistribute it and/or modify
    it under the terms of the GNU General Public License as published by
    the Free Software Foundation; either version 2 of the License, or
    (at your option) any later version.
*/
#import <AppKit/AppKit.h>
#import "Application/PDFViewerController.h"
#import "Document/PDFViewerDocument.h"

/**
 * PDFViewer — entry point.
 *
 * In GNUstep, NSDocumentController reads NSTypes from the bundle's
 * Info.plist but only recognises NSUnixExtensions (not NSExtensions).
 * The custom controller subclass must also be instantiated before
 * NSApplicationMain so it becomes the sharedDocumentController.
 *
 * We create the PDFViewerController here so it registers as the
 * shared controller before the nib loads.
 */
int
main(int argc, const char *argv[])
{
    /* Force PDFViewerController to become the shared document controller.
     * This must happen before NSApplicationMain loads the main nib. */
    [PDFViewerController sharedDocumentController];

    return NSApplicationMain(argc, argv);
}
