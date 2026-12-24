/*
 * Copyright 2026 Async-IO.org
 *
 * Licensed under the Apache License, Version 2.0 (the "License"); you may not
 * use this file except in compliance with the License. You may obtain a copy of
 * the License at
 *
 * http://www.apache.org/licenses/LICENSE-2.0
 *
 * Unless required by applicable law or agreed to in writing, software
 * distributed under the License is distributed on an "AS IS" BASIS, WITHOUT
 * WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied. See the
 * License for the specific language governing permissions and limitations under
 * the License.
 */
// ABOUTME: Recognizes the iOS Home Screen (icon grid above the Search pill) and a folder opened from it, from one OCR read.
// ABOUTME: Lets look-only checks know Pocket is on the Home Screen, not in an app; anything less than a strong match is no match.

import Foundation
import HelperLib

/// Pure recognition of SpringBoard screens. The Home Screen is a grid of
/// icon labels in four evenly spaced columns (a folder's: three), every label above the
/// Search pill sitting in one of them; a folder is such a grid under a title,
/// entered only from the Home Screen whose label it is, and kept only while
/// that title stays. A screen that only partly fits is not recognized, so a
/// look-only app is never mistaken for one.
enum SpringBoardRecognizer {

    /// Fewest label rows of the grid.
    static let minGridRows = 3

    /// Fewest labels in a row for it to count as a grid row.
    static let minLabelsPerRow = 2

    /// How many columns an iPhone Home Screen grid has.
    static let homeColumns = 4

    /// How many columns an iPhone folder grid has.
    static let folderColumns = 3

    /// How far apart neighbouring icon columns sit, in points (measured: 76 to 80).
    static let columnSpacing = 60.0...100.0

    /// How far, in points, a value may sit from the first of its row or column.
    static let bandTolerance = 20.0

    /// How far, in points, a label may sit from the first of its column. Wider
    /// than a row's: iOS draws a cloud before an offloaded app's name, which
    /// shifts the label, and some icons hold text of their own (Cue's phone, 24
    /// Dec 2026: ".US" at 267 in an icon labelled at 246). Half the narrowest
    /// column spacing, so two columns never share a band.
    static let columnTolerance = 30.0

    /// Longest icon label OCR returns (iOS cuts longer names with an ellipsis).
    static let maxLabelLength = 24

    /// Labels sit below the status bar: this fraction of the window height.
    static let statusBarFraction = 0.1

    /// A folder's title sits in this top fraction of the window.
    static let folderTitleFraction = 0.35

    /// What `elements` shows, given what Pocket knew was in front before:
    /// the Home Screen, a folder opened from it, or nil for anything else.
    static func classify(elements: [TapPoint], windowHeight: Double, previous: FrontApp) -> FrontApp? {
        guard windowHeight > 0 else { return nil }
        let labels = iconLabels(elements, windowHeight: windowHeight)
        if let pill = SpotlightDetector.homeSearchPill(in: elements, windowHeight: windowHeight) {
            let grid = labels.filter { $0.tapY < pill.tapY }
            guard isGrid(grid, columns: homeColumns) else { return nil }
            return .springBoard(labels: Set(grid.map { HomeScreenAppIcon.fold($0.text) }), folder: nil)
        }
        guard case .springBoard(let homeLabels, let openFolder) = previous else { return nil }
        let titleBand = windowHeight * folderTitleFraction
        let top = labels.filter { $0.tapY <= titleBand }
        // The title is the topmost label, alone on its line.
        guard let title = top.min(by: { $0.tapY < $1.tapY }) else { return nil }
        let name = HomeScreenAppIcon.fold(title.text)
        guard top.filter({ abs($0.tapY - title.tapY) <= bandTolerance }).count == 1,
              homeLabels.contains(name), openFolder == nil || openFolder == name else { return nil }
        let grid = labels.filter { $0.tapY > title.tapY + bandTolerance }
        guard isGrid(grid, columns: folderColumns) else { return nil }
        return .springBoard(labels: homeLabels, folder: name)
    }

    /// Text that can be an icon label: below the status bar, short, with a letter.
    static func iconLabels(_ elements: [TapPoint], windowHeight: Double) -> [TapPoint] {
        elements.filter { element in
            let text = element.text.trimmingCharacters(in: .whitespaces)
            return element.tapY > windowHeight * statusBarFraction
                && (2...maxLabelLength).contains(text.count)
                && text.contains { $0.isLetter }
        }
    }

    /// Whether `labels` form an icon grid: enough rows of several labels, in
    /// exactly `columns` columns at icon spacing, and no label outside a column.
    static func isGrid(_ labels: [TapPoint], columns count: Int) -> Bool {
        let rows = bands(labels.map(\.tapY)).filter { $0.count >= minLabelsPerRow }
        guard rows.count >= minGridRows else { return false }
        let columns = bands(labels.map(\.tapX), tolerance: columnTolerance)
        guard columns.count == count else { return false }
        let centers = columns.map { $0.reduce(0, +) / Double($0.count) }
        return zip(centers, centers.dropFirst()).allSatisfy { columnSpacing.contains($1 - $0) }
    }

    /// `values` grouped into bands: each band holds the values no more than
    /// `tolerance` past its first, so a slow drift never chains into one band.
    static func bands(_ values: [Double], tolerance: Double = bandTolerance) -> [[Double]] {
        var groups: [[Double]] = []
        for value in values.sorted() {
            if let first = groups.last?.first, value - first <= tolerance {
                groups[groups.count - 1].append(value)
            } else {
                groups.append([value])
            }
        }
        return groups
    }
}
