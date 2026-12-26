"""How each demo tape is dressed: every Spindle Studio option is used across the set, and
each tape has its own. Read by scripts/make_demo_backup.py. All names are made up.

One lettering colour is shared by side A's label, the J-card and the spine, and a label's
paper is multiplied over its lettering too, so lettering is dark on light papers and
spines, and light only on the dark Meridian card.
"""


def look(shell, finish, condition, hubs, ribbon, screws, frame, type, sound, a, b, names, notes,
         jcard, accent, card, inside, dedication, spine, case, tray, back, art, liner):
    """a, b: (label, ink, paper, lettering, backing). names, notes: each side's own.
    card: the printed card's format. case, tray: (kind, colour or None).
    back: (layout, recorded, year, imprint, catalogue number)."""
    l = {
        "labelPaper": a[2], "lettering": a[3], "textBacking": a[4] or None,
        "sideB": {k: v for k, v in dict(label=b[0], ink=b[1], labelPaper=b[2], lettering=b[3],
                                        textBacking=b[4] or None).items() if v is not None},
        "sideTitleA": names[0], "sideTitleB": names[1], "sideNoteA": notes[0], "sideNoteB": notes[1],
        "finish": finish, "condition": condition, "ribbon": ribbon, "screws": screws, "windowFrame": frame,
        "typeName": type, "sounds": sound, "jcardAccent": accent, "jcardFormat": card, "inside": inside,
        "dedication": dedication, "spineText": spine[0], "spineColor": spine[1],
        "casePlastic": case[0], "caseTint": case[1], "tray": tray[0], "trayColor": tray[1],
        "backLayout": back[0], "recorded": back[1], "releaseYear": back[2], "imprint": back[3],
        "catalogNumber": back[4],
    }
    return {"shell": shell, "hubs": hubs, "label": a[0], "ink": a[1], "jcard": jcard, "art": art,
            "linerNotes": liner, "look": {k: v for k, v in l.items() if v is not None}}


LOOKS = {
    "Paper Trail": look(
        "champagne", "satin", "used", "gold", "brown", "gold", "#B5573B", "ARCHIVAL", "heavy",
        ("archive", "precisionPrint", "#FBF1DC", "#3A2A22", False),
        ("kraft", "typewriter", "#FFF3DC", "#3A2115", False),
        (None, "The Back Room"), ("Filed in order", "Misfiled on purpose"),
        "archive", "#B5573B", "extended", "stacked", "For whoever opens this drawer next.",
        ("Paper Trail · Reel 1", "#E3B98F"), ("clear", None), ("colour", "#B5573B"),
        ("detailsFirst", "in the reading room", "1984", "Drawer Nine", "DN-014"), "files",
        "Recorded after closing time, with the radiators on.\n\nEvery title came off an index card. "
        "The cards went back in the wrong order, and we liked it better that way."),
    "Field Notes": look(
        "charcoal_matte", "matte", "fresh", "red", "black", "black", "#E2502A", "GRID 60", "standard",
        ("index", "precisionPrint", "#FFF6EA", "#26272B", False),
        ("minimal", "rubOn", "#FFD9C4", "#A62B12", False),
        (None, "Second Survey"), ("Measured twice", "Cut once"),
        "index", "#E2502A", "standard", "sideBySide", "To the team that carried the tripod.",
        ("Field Notes 02", "#F28A62"), ("frosted", None), ("black", None),
        ("songs", "on site, in the wind", "1988", "Index Club", "IC-002"), "plot",
        "Pencil, graph paper and one very long tape measure."),
    "Evergreen": look(
        "graphite", "glossy", "fresh", "gold", "grey", "gold", "#C3A45B", "RESERVE", "heavy",
        ("meridian", "precisionPrint", "#FFF7E2", "#F2E4B8", False),
        ("meridian", "listeningRoom", "#E9F5E4", "#F6EED2", False),
        (None, "Under the Canopy"), ("Roots", "Branches"),
        "meridian", "#D8B765", "extended", "dedicationFirst", "For the long walk home, and whoever walks it with you.",
        ("Evergreen", "#1E3A2B"), ("tinted", "#4F8F6B"), ("colour", "#1E3A2B"),
        ("simple", "in a cabin, October", "1982", "Meridian Line", "ML-101"), "forest",
        "Played slowly, on purpose.\n\nThe creak at the start of side B is the porch."),
    "Fast Lanes": look(
        "teal_tint", "smoked", "used", "cobalt", "clearLeader", "silver", "#3E5E99", "TURBO", "light",
        ("vector", "precisionPrint", "#EAF4FF", "#1C2F57", False),
        ("hifi", "precisionPrint", "#FFFFFF", "#1B2A4A", False),
        (None, "Night Laps"), ("Flat out", "Cool-down lap"),
        "vector", "#2F62B8", "standard", "stacked", "For the passenger seat, which never complained.",
        ("Fast Lanes >>>", "#8FB6EE"), ("tinted", "#3E78C8"), ("colour", "#2F62B8"),
        ("songs", "between two exits", "1989", "Vector Club", "VC-300"), "lanes",
        "Best above forty and below the limit."),
    "Night Drive": look(
        "black", "glossy", "fresh", "red", "black", "gold", "#FF3F8E", "NEON", "heavy",
        ("artwork", "rubOn", "#FFE6F2", "#4A0D3F", False),
        ("vector", "rubOn", "#FFD3E8", "#5A1048", False),
        (None, "Coastline"), ("City", "Coast"),
        None, "#D61F75", "extended", "stacked", "Windows down. Volume up. Phones in the glovebox.",
        ("NIGHT DRIVE", "#FF8CC0"), ("tinted", "#B04BE0"), ("colour", "#FF3F8E"),
        ("detailsFirst", "after midnight", "1986", "Neon Harbor", "NH-086"), "grid",
        "Made for the hour when every light turns green."),
    "Summer '86": look(
        "clear", "glossy", "vintage", "red", "brown", "silver", "#F0A83C", "SUNNY", "light",
        ("stripes", "feltTip", "#FFF4DC", "#B2361A", False),
        ("personal", "ballpointPen", "#FFF6E0", "#1F4E96", False),
        (None, "Fireflies"), ("Daytime", "After dark"),
        None, "#E0562A", "extended", "dedicationFirst", "Jess, this is every song from the pool. Don't leave it on the dashboard. Sam",
        ("Summer '86  for Jess", "#FFDB8F"), ("clear", None), ("colour", "#F28C2E"),
        ("songs", "on Sam's bedroom floor", "1986", "Sam's Tapes", "SAM-07"), "pool",
        "Side A is for the walk there. Side B is for the walk home.\n\nIf the last song cuts off, "
        "sing the rest. You know how it goes."),
    "Kitchen Radio": look(
        "amber", "satin", "used", "white", "brown", "gold", "#7A3E1D", "HOMEMADE", "quiet",
        ("kraft", "listeningRoom", "#FFEBCB", "#4A2412", False),
        ("analog", "precisionPrint", "#FFF3DE", "#5A2A12", False),
        (None, "Flour on the Floor"), ("Coffee", "Pancakes"),
        None, "#C8651B", "standard", "sideBySide", "For Sundays. No hurry.",
        ("Kitchen Radio", "#F2B56B"), ("tinted", "#E0912F"), ("smoke", None),
        ("simple", "next to the toaster", "1979", "Second Cup", "CUP-02"), "kitchen",
        "The hum is the fridge. We tried it without the hum and nobody liked it."),
    "Analog Hearts": look(
        "smoke", "smoked", "vintage", "gold", "brown", "gold", "#E0A84A", "WARM", "heavy",
        ("artwork", "listeningRoom", "#FFF0DA", "#5B1B33", False),
        ("archive", "listeningRoom", "#FFE9D6", "#6A2132", False),
        (None, "Rewind Me"), ("Hello", "Goodbye"),
        None, "#C2416B", "extended", "stacked", "I taped over the sad one.",
        ("Analog Hearts", "#F6B36A"), ("clear", None), ("colour", "#8E2F57"),
        ("detailsFirst", "on a rainy Tuesday", "1983", "Velvet Static", "VS-010"), "sunset",
        "Four tracks, one microphone, two people not looking at each other."),
    "Road Trip": look(
        "cobalt", "glossy", "vintage", "white", "grey", "silver", "#FFC83D", "HIWAY 90", "standard",
        ("studio_take", "feltTip", "#FFF8E6", "#1B2F6B", False),
        ("classic", "rubOn", "#E4EEFF", "#16306E", False),
        (None, "The Way Back"), ("Snacks included", "Out of snacks"),
        None, "#D8502B", "standard", "sideBySide", "Whoever is driving picks the side.",
        ("ROAD TRIP / both ways", "#FFD25E"), ("tinted", "#3F6FD8"), ("colour", "#FFC83D"),
        ("songs", "in the driveway", "1987", "Side Quests", "SQ-045"), "road",
        "Nine hundred miles, eleven songs, one wrong turn we don't talk about."),
    "Late Bloomers": look(
        "mint", "frosted", "fresh", "smoke", "clearLeader", "silver", "#F2A7C3", "SPRING", "light",
        ("artwork", "ballpointPen", "#F0FFF4", "#17513F", False),
        ("minimal", "ballpointPen", "#FFDCE8", "#8A2553", False),
        (None, "Garden Gate"), ("Seeds", "Petals"),
        None, "#D0578A", "extended", "dedicationFirst", "Everything opens when it's ready.",
        ("Late Bloomers", "#A9E2C6"), ("frosted", None), ("colour", "#F2A7C3"),
        ("simple", "in the greenhouse", "1991", "Fern & Fable", "FF-023"), "bloom",
        "Recorded with the greenhouse door open. The bees are uncredited."),
    "Garage Sessions": look(
        "red", "satin", "vintage", "black", "black", "black", "#1A1A1A", "LOUD", "heavy",
        ("minimal", "rubOn", "#FFF1C9", "#9C1414", False),
        ("index", "rubOn", "#FFE9B8", "#1E1E1E", False),
        (None, "Neighbors Called"), ("Loud", "Louder"),
        None, "#C21A1A", "standard", "stacked", "Sorry about the wall.",
        ("GARAGE SESSIONS", "#F4C542"), ("smoke", None), ("black", None),
        ("songs", "behind the lawnmower", "1981", "Loud Neighbors", "LN-001"), "garage",
        "One take each. The second takes were worse."),
    "Slow Dance Club": look(
        "pink", "satin", "fresh", "gold", "clearLeader", "gold", "#7A2E8C", "SOFT", "quiet",
        ("artwork", "listeningRoom", "#FFEAF2", "#6B1B4E", False),
        ("personal", "feltTip", "#FFE3EE", "#8C2466", False),
        (None, "Last Dance"), ("Hand on shoulder", "Head on shoulder"),
        None, "#C24B78", "extended", "dedicationFirst", "Save me the last one on side B. Rosa",
        ("Slow Dance Club", "#F5B3CF"), ("tinted", "#E070A8"), ("colour", "#7A2E8C"),
        ("detailsFirst", "in the school gym", "1985", "Mixed by Rosa", "ROSA-3"), "rings",
        "Rules of the club: no fast songs, no standing by the wall, no leaving before side B ends."),
    "Rainy Sunday": look(
        "white", "matte", "used", "smoke", "grey", "silver", "#7E93A8", "QUIET", "quiet",
        ("classic", "typewriter", "#E3EDF6", "#2B3D52", False),
        ("personal", "listeningRoom", "#DDEAF5", "#2A4058", False),
        (None, "Tea Steam"), ("Drizzle", "Downpour"),
        None, "#4F7391", "standard", "sideBySide", "Stay in. It's fine.",
        ("Rainy Sunday", "#B9CFE2"), ("frosted", None), ("smoke", None),
        ("simple", "by the window", "1990", "Quiet Hours", "QH-007"), "rain",
        "The rain is real. We waited three weeks for it."),
    "Tidal": look(
        "frosted_blue", "frosted", "fresh", "cobalt", "clearLeader", "silver", "#1D8FB8", "DEEP", "light",
        ("artwork", "precisionPrint", "#E8FAFF", "#0B3557", False),
        ("studio_take", "feltTip", "#DDF5FA", "#0E4A66", False),
        (None, "Low Tide"), ("Coming in", "Going out"),
        None, "#1D8FB8", "extended", "stacked", "Hold it up to your ear.",
        ("T I D A L", "#8FDCEB"), ("tinted", "#48B4D6"), ("clear", None),
        ("songs", "two steps from the water", "1992", "Blue Lagoon Society", "BLS-12"), "waves",
        "Sand in the deck was removed with a paintbrush."),
    "Study Hall": look(
        "smoke", "matte", "used", "white", "black", "silver", "#D9E021", "FOCUS", "quiet",
        ("kraft", "ballpointPen", "#FFF6D6", "#1F2E5C", False),
        ("index", "typewriter", "#FFF9C9", "#2A2A2A", False),
        (None, "All-Nighter"), ("Chapter one", "Chapter twelve"),
        None, "#6D8B1F", "standard", "sideBySide", "You've got this. Also, sleep.",
        ("Study Hall  (quiet pls)", "#DCE36A"), ("clear", None), ("colour", "#C7D21E"),
        ("detailsFirst", "third floor, back table", "1994", "Finals Week", "FW-404"), "desk",
        "No words on side A. A few on side B, once you've earned them."),
    "Pop Rocks": look(
        "white", "glossy", "fresh", "red", "clearLeader", "gold", "#00B3A6", "FIZZY", "light",
        ("artwork", "feltTip", "#FFF6E8", "#B5206B", False),
        ("stripes", "feltTip", "#FFE9F4", "#5B3FC0", False),
        (None, "Sugar Rush"), ("Fizz", "Pop"),
        None, "#E0356F", "extended", "stacked", "Do not play before bedtime.",
        ("POP! ROCKS!", "#FFD3E8"), ("tinted", "#FF6FB0"), ("colour", "#00B3A6"),
        ("songs", "at the candy counter", "1995", "Candy Shop", "YUM-23"), "dots",
        "Best enjoyed at a volume your teeth can feel."),
    "Disco Basement": look(
        "graphite", "glossy", "used", "gold", "grey", "gold", "#B77BE8", "DANCE", "heavy",
        ("meridian", "rubOn", "#FFE9C8", "#FFE08A", False),
        ("hifi", "precisionPrint", "#F6E6FF", "#3A1560", False),
        (None, "Mirror Ball"), ("Lights down", "Lights up"),
        "meridian", "#E0B040", "extended", "sideBySide", "Mind the third stair.",
        ("DISCO BASEMENT", "#4A1C78"), ("tinted", "#9A5BE0"), ("colour", "#E0B040"),
        ("detailsFirst", "under the laundry room", "1978", "Glitter Union", "GU-078"), "checker",
        "The mirror ball is a colander. Nobody noticed until the lights came on."),
    "Horizon": look(
        "cobalt", "frosted", "fresh", "cobalt", "clearLeader", "silver", "#9BE3C3", "POLAR", "light",
        ("vector", "listeningRoom", "#E2FBF2", "#0B2F52", False),
        ("artwork", "listeningRoom", "#E6F7FF", "#0B2F52", False),
        ("Northbound", "Snowfield"), ("Dusk", "Dawn"),
        "vector", "#1F6F8B", "standard", "dedicationFirst", "Look up.",
        ("Horizon 66° N", "#A7E8D6"), ("frosted", None), ("colour", "#3FB6A8"),
        ("simple", "on the last ferry north", "1993", "Polar Bands", "PB-066"), "bands",
        "Three bands of green over the harbor, and nobody said a word until the ferry docked."),
    "Demo Tape": look(
        "clear", "satin", "used", "red", "brown", "gold", "#C8452B", "SPINDLE", "standard",
        ("studio_take", "feltTip", "#FFF2DC", "#8A2A16", False),
        ("analog", "precisionPrint", "#FFF6E6", "#5A2A12", False),
        (None, "Night Drive"), ("Two songs", "And one more"),
        None, "#C8452B", "extended", "dedicationFirst", "Welcome. Press play.",
        ("Demo Tape", "#F7BE9F"), ("clear", None), ("colour", "#C8452B"),
        ("songs", "at Spindle House", "2026", "Spindle House Band", "SHB-001"), "moon",
        "Three original songs, made for this tape."),
}
# A busy label with a soft panel behind its lettering.
for _title, _side in (("Garage Sessions", "b"), ("Study Hall", "b"), ("Kitchen Radio", "a"), ("Rainy Sunday", "a"), ("Pop Rocks", "b")):
    _l = LOOKS[_title]["look"]
    (_l if _side == "a" else _l["sideB"])["textBacking"] = True
