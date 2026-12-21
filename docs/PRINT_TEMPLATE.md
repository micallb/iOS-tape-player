# Spindle print template

What Spindle Studio's print export (`StudioExports.jcardPDF`, Export › Print-ready J-card) lays out, so a printed card and labels fit a standard compact cassette case. Cases and cassettes vary a little between makers: print at 100% (Actual size, never Fit to page), measure the 50 mm check bar, and test the fit before trimming.

## J-card

Printed one-sided, on A4 or US Letter (chosen from the phone's region), card stock of about 160 to 200 g/m² folds best.

| Panel | Width | Notes |
| --- | --- | --- |
| Back panel (flap) | 25.4 mm | Each side's songs and total, then the details that are filled in |
| Spine | 12.7 mm | Reads from the foot up |
| Front | 63.5 mm | The cover |
| Fold-out (fold-out format only) | 63.5 mm | The inside: folds back behind the front, printed side facing the tape |

All panels are 101.6 mm tall. Solid corner marks are the cut lines; dashed marks above and below the card are the folds.

**Standard card, inside page.** With "The inside, for double-sided printing" on, page 2 carries the inside panel mirrored, to print on the back of page 1 (double-sided, flip on the long edge). Printer duplex alignment varies: hold the sheet to the light to check before cutting.

## Cassette labels

One label per side, 82.4 x 41.4 mm: the printed area on the face of the cassette (`CassettePaths.labelRect`), drawn without the shell. The outline is the cut line; the dotted shape is the window, to cut out or leave. Print on full-sheet label paper.

## Liner-note inserts

Pages of 63.5 x 101.6 mm panels, four to a sheet with cut marks, the notes set in type and broken over as many panels as they need.

## Artwork images

Export › Artwork makes PNGs at three times Spindle's drawing size: the cassette, either side's label (transparent around it), the spine, and the J-card's front, inside and back panel.

Nothing here records or exports audio.
