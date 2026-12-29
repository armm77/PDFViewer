/*
    Project: PDFViewer
    Copyright (C) 2020-2026 Andres Morales

    This program is free software; you can redistribute it and/or modify
    it under the terms of the GNU General Public License as published by
    the Free Software Foundation; either version 2 of the License, or
    (at your option) any later version.
*/
#import "PDFFontSubstitutes.h"

#include <fontconfig/fontconfig.h>

NSString * const PDFFontSubstitutesKey = @"PDFViewerFontSubstitutes";

static NSString * const CondensedSuffix = @" Condensed";

static FcConfig *configured = NULL;   /* the one that has the substitutes */

/* ── The table ── */

/* Without it fontconfig gives its default font, a wide sans serif, to every
 * typeface it does not know. The letters keep the positions computed for the
 * original, so the substitutes are those with the nearest widths, compared with
 * the published metrics of the originals where there are any.
 *
 * Each row has the names, of which a part is enough ("Garamond" also covers
 * "ITCGaramond"), and their substitutes, the best first. When several apply the
 * last one wins: the special cases are after the general ones. */
static NSArray *Table(void)
{
    static NSArray *table = nil;
    if (table != nil) return table;

    table = @[
        /* Serif */
        @[ @[ @"Caslon", @"Bodoni", @"Galliard", @"Berling", @"Minion", @"Fenice",
              @"Stone Serif", @"Charter", @"Utopia", @"Didot", @"Walbaum" ],
           @[ @"Bitstream Charter", @"Times New Roman" ] ],
        @[ @[ @"Garamond", @"Baskerville", @"Sabon", @"Plantin", @"Schneidler",
              @"Trump Mediaeval", @"Caxton" ],
           @[ @"Bitstream Charter", @"P052", @"Times New Roman" ] ],
        @[ @[ @"Palatino", @"Book Antiqua", @"Melior" ],
           @[ @"P052", @"Bitstream Charter", @"Times New Roman" ] ],
        @[ @[ @"Times Ten", @"Bembo", @"Janson", @"Goudy", @"Granjon", @"Perpetua",
              @"Centaur", @"Cheltenham", @"AGaramond", @"Adobe Garamond",
              @"Bauer Bodoni" ],
           @[ @"Times New Roman" ] ],
        @[ @[ @"Century", @"Clarendon", @"Tiffany" ],
           @[ @"C059", @"P052", @"Times New Roman" ] ],
        @[ @[ @"Bookman" ],
           @[ @"URW Bookman", @"C059", @"Times New Roman" ] ],
        /* Sans serif */
        @[ @[ @"Univers", @"Futura", @"Frutiger", @"Myriad", @"Akzidenz", @"Optima",
              @"Franklin Gothic", @"Trade Gothic", @"News Gothic",
              @"Helvetica Neue", @"Swiss 721", @"Stone Sans", @"Goudy Sans" ],
           @[ @"Helvetica" ] ],
        @[ @[ @"Avant Garde", @"Century Gothic" ],
           @[ @"URW Gothic", @"Helvetica" ] ],
        @[ @[ @"Gill Sans", @"Helvetica Narrow", @"Arial Narrow",
              @"Univers Condensed", @"Futura Condensed", @"Frutiger Condensed",
              @"Myriad Condensed", @"Akzidenz Condensed",
              @"Franklin Gothic Condensed", @"Trade Gothic Condensed",
              @"News Gothic Condensed", @"Helvetica Neue Condensed",
              @"Swiss 721 Condensed" ],
           @[ @"Nimbus Sans Narrow", @"Helvetica" ] ],
        /* Others */
        @[ @[ @"Letter Gothic", @"Lucida Console", @"Monaco" ],
           @[ @"DejaVu Sans Mono", @"Liberation Mono", @"Courier" ] ],
        @[ @[ @"Prestige Elite" ], @[ @"Courier" ] ],
        @[ @[ @"Zapf Chancery" ], @[ @"Z003" ] ],
        @[ @[ @"Symbol" ], @[ @"Standard Symbols PS" ] ],
        @[ @[ @"Zapf Dingbats" ], @[ @"D050000L" ] ],
    ];
    return table;
}

/* ── Names ── */

/* "Zapf Dingbats", "ZapfDingbats" and "Zapf-Dingbats" are the same font. */
static NSString *PlainName(NSString *name)
{
    name = [[name lowercaseString] stringByReplacingOccurrencesOfString:@" "
                                                             withString:@""];
    return [name stringByReplacingOccurrencesOfString:@"-" withString:@""];
}

NSString *PDFFontSubstituteKeyForFamily(NSDictionary *chosen, NSString *family)
{
    if (chosen[family] != nil) return family;

    NSString *plain = PlainName(family);
    for (NSString *key in chosen) {
        if ([PlainName(key) isEqualToString:plain]) return key;
    }
    return nil;
}

/* The value of the preference is a name or a list of them. */
static NSArray *NamesInValue(id value)
{
    NSMutableArray *names = [NSMutableArray array];
    NSArray        *list  = [value isKindOfClass:[NSArray class]] ? value
                          : (value != nil) ? @[ value ] : @[ ];

    for (id name in list) {
        if ([name isKindOfClass:[NSString class]] && [name length] > 0) {
            [names addObject:name];
        }
    }
    return names;
}

NSArray *PDFSubstitutedFontFamilies(void)
{
    NSMutableArray *families = [NSMutableArray array];

    for (NSArray *row in Table()) {
        [families addObjectsFromArray:row[0]];
    }
    return [families sortedArrayUsingSelector:@selector(caseInsensitiveCompare:)];
}

NSArray *PDFInstalledFontFamilies(void)
{
    NSMutableSet *names   = [NSMutableSet set];
    FcPattern    *pattern = FcPatternBuild(NULL, FC_SCALABLE, FcTypeBool, FcTrue,
                                           (char *)NULL);
    FcObjectSet  *objects = FcObjectSetBuild(FC_FAMILY, (char *)NULL);
    FcFontSet    *fonts   = FcFontList(NULL, pattern, objects);

    for (int i = 0; fonts != NULL && i < fonts->nfont; i++) {
        FcChar8 *family = NULL;
        if (FcPatternGetString(fonts->fonts[i], FC_FAMILY, 0, &family)
                == FcResultMatch) {
            NSString *name = [NSString stringWithUTF8String:(const char *)family];
            if ([name length] > 0) [names addObject:name];
        }
    }
    if (fonts != NULL) FcFontSetDestroy(fonts);
    FcObjectSetDestroy(objects);
    FcPatternDestroy(pattern);

    return [[names allObjects]
               sortedArrayUsingSelector:@selector(caseInsensitiveCompare:)];
}

NSString *PDFAutomaticFontSubstitute(NSString *family)
{
    NSArray *installed = PDFInstalledFontFamilies();

    for (NSArray *row in Table()) {
        if (![row[0] containsObject:family]) continue;
        for (NSString *name in row[1]) {
            if ([installed containsObject:name]) return name;
        }
    }
    return nil;
}

/* ── The rules of fontconfig ── */

/* The names come from the preferences too, where they can have any character. */
static NSString *XMLText(NSString *text)
{
    text = [text stringByReplacingOccurrencesOfString:@"&" withString:@"&amp;"];
    text = [text stringByReplacingOccurrencesOfString:@"<" withString:@"&lt;"];
    return [text stringByReplacingOccurrencesOfString:@">" withString:@"&gt;"];
}

/* The substitutes go after the name asked for, which is thus tried first, and
 * before those of the rules already added. Only that name is compared, and not
 * the ones that other rules have added. */
static void AddRules(NSMutableString *xml, NSString *family, NSArray *substitutes)
{
    NSString *width = @"";

    if ([substitutes count] == 0) return;

    /* Poppler gives the width apart from the name. */
    if ([family length] > [CondensedSuffix length] &&
        ([family hasSuffix:CondensedSuffix] || [family hasSuffix:@"-Condensed"])) {
        family = [family substringToIndex:[family length] - [CondensedSuffix length]];
        width  = @"<test name=\"width\" compare=\"less_eq\">"
                 @"<const>semicondensed</const></test>";
    }

    /* The names of the fonts of a PDF have no spaces. */
    NSSet *names = [NSSet setWithObjects:family,
        [family stringByReplacingOccurrencesOfString:@" " withString:@""],
        [family stringByReplacingOccurrencesOfString:@" " withString:@"-"], nil];

    for (NSString *name in names) {
        if ([name length] == 0) continue;
        [xml appendFormat:@"<match target=\"pattern\">%@"
                          @"<test qual=\"first\" name=\"family\" compare=\"contains\">"
                          @"<string>%@</string></test>"
                          @"<edit name=\"family\" mode=\"append\" binding=\"same\">",
                          width, XMLText(name)];
        for (NSString *substitute in substitutes) {
            [xml appendFormat:@"<string>%@</string>", XMLText(substitute)];
        }
        [xml appendString:@"</edit></match>"];
    }
}

static NSString *Rules(void)
{
    NSDictionary        *chosen = [[NSUserDefaults standardUserDefaults]
                                      dictionaryForKey:PDFFontSubstitutesKey];
    NSMutableDictionary *others = [NSMutableDictionary dictionary];
    NSMutableString     *xml    = [NSMutableString stringWithString:
                                      @"<?xml version=\"1.0\"?><fontconfig>"];

    if (chosen != nil) [others setDictionary:chosen];

    for (NSArray *row in Table()) {
        for (NSString *family in row[0]) {
            NSArray  *names = @[ ];
            NSString *key   = PDFFontSubstituteKeyForFamily(chosen, family);
            if (key != nil) {
                names = NamesInValue(chosen[key]);
                [others removeObjectForKey:key];
            }
            AddRules(xml, family, [names arrayByAddingObjectsFromArray:row[1]]);
        }
    }

    /* Those that are not in the table: the longest name, the most precise, wins. */
    NSArray *keys = [[others allKeys] sortedArrayUsingComparator:
        ^NSComparisonResult(NSString *a, NSString *b) {
            return [@([a length]) compare:@([b length])];
        }];
    for (NSString *key in keys) {
        AddRules(xml, key, NamesInValue(others[key]));
    }

    [xml appendString:@"</fontconfig>"];
    return xml;
}

void PDFInstallFontSubstitutes(void)
{
    FcConfig *current = FcConfigGetCurrent();

    /* fontconfig makes a new configuration when the installed fonts change. */
    if (current == NULL || current == configured) {
        return;
    }
    if (!FcConfigParseAndLoadFromMemory(current,
                                        (const FcChar8 *)[Rules() UTF8String],
                                        FcTrue)) {
        NSLog(@"PDFViewer: the font substitutes could not be loaded");
    }
    configured = current;
}

void PDFFontSubstitutesDidChange(void)
{
    /* The rules are added again, and the last ones win over those there were. */
    configured = NULL;
}
