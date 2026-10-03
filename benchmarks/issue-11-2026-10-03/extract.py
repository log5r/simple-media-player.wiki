#!/usr/bin/env python3
"""Extract LibraryAlbum/MediaItem/L10n from an application-source snapshot."""
from pathlib import Path
import sys

view_path, models_path, l10n_path, out_path = map(Path, sys.argv[1:])
source = view_path.read_text()
marker = "struct LibraryAlbum: Identifiable {"
start = source.index(marker)
depth = 0
end = start
for position in range(source.index("{", start), len(source)):
    character = source[position]
    if character == "{":
        depth += 1
    elif character == "}":
        depth -= 1
        if depth == 0:
            end = position + 1
            break
album = source[start:end]
album = album.replace("private static func summarizedArtist", "static func summarizedArtist")
out_path.mkdir(parents=True, exist_ok=True)
(out_path / "LibraryAlbum.swift").write_text("import Foundation\n\n" + album + "\n")
(out_path / "MediaItem.swift").write_text(models_path.read_text())
(out_path / "Localization.swift").write_text(l10n_path.read_text())

# Count comparisons separately from timings; keep the measured function uninstrumented.
summary_start = album.index("    static func summarizedArtist")
summary_end = album.index("\n    private static func trackComesBefore", summary_start)
summary = album[summary_start:summary_end]
summary = summary.replace("static func summarizedArtist", "static func countedSummary")
summary = summary.replace("-> String {", "-> String {\n        comparisonCount = 0", 1)
summary = summary.replace("$0.localizedStandardCompare(artist)", "compare($0, artist)")
summary = summary.replace("firstArtist.localizedStandardCompare(item.displayArtist)", "compare(firstArtist, item.displayArtist)")
(out_path / "CountedSummary.swift").write_text("""import Foundation

enum CountedSummary {
    static var comparisonCount = 0

    private static func compare(_ lhs: String, _ rhs: String) -> ComparisonResult {
        comparisonCount += 1
        return lhs.localizedStandardCompare(rhs)
    }

""" + summary + "\n}\n")
