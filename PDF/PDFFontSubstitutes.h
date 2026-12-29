/*
    Project: PDFViewer
    Copyright (C) 2020-2026 Andres Morales

    This program is free software; you can redistribute it and/or modify
    it under the terms of the GNU General Public License as published by
    the Free Software Foundation; either version 2 of the License, or
    (at your option) any later version.
*/
#import <Foundation/Foundation.h>

/* The fonts used in place of those that a document names but does not embed,
 * for this application only. A typeface that is installed is always used itself.
 *
 * The preference has the choices of the user: a dictionary from the name of a
 * font, or a part of it, to the name of its substitute or to a list of them. */
extern NSString * const PDFFontSubstitutesKey;

/** Gives the substitutes to fontconfig. Call it before opening a document. */
void PDFInstallFontSubstitutes(void);

/** Call it after changing the preference: it counts for the documents opened
 *  from then on. */
void PDFFontSubstitutesDidChange(void);

/** The names of the fonts that have a substitute, sorted. */
NSArray *PDFSubstitutedFontFamilies(void);

/** The substitute a font has without a choice of the user: nil if it is left to
 *  fontconfig. */
NSString *PDFAutomaticFontSubstitute(NSString *family);

/** The choice of the user in a dictionary as that of the preference, whichever
 *  way its name is written there, with the key it has; nil if there is none. */
NSString *PDFFontSubstituteKeyForFamily(NSDictionary *chosen, NSString *family);

/** The fonts that can be a substitute, sorted. */
NSArray *PDFInstalledFontFamilies(void);
