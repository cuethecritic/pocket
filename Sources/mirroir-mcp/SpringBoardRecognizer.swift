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
/// icon labels (rows of two to four, in at most four columns) with the
/// Search pill above the Dock; a folder is a grid under a title that was a
/// label on the Home Screen read just before. A screen that only partly
/// fits is not recognized, so a look-only app is never mistaken for one.
enum SpringBoardRecognizer {

    /// Fewest label rows of the grid.
    static let minGridRows = 3

    /// Fewest labels in a row for it to count as a grid row.
    static let minLabelsPerRow = 2

    /// Most columns a Home Screen or folder grid has.
    static let maxColumns = 4

    /// How far apart, in points, two labels may sit and share a row or column.
    static let bandTolerance = 20.0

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
            guard isGrid(grid) else { return nil }
            return .springBoard(labels: Set(grid.map { HomeScreenAppIcon.fold($0.text) }), folder: nil)
        }
        guard case .springBoard(let homeLabels, _) = previous else { return nil }
        let titleBand = windowHeight * folderTitleFraction
        let titles = labels.filter { $0.tapY <= titleBand && homeLabels.contains(HomeScreenAppIcon.fold($0.text)) }
        guard titles.count == 1, let title = titles.first else { return nil }
        let grid = labels.filter { $0.tapY > title.tapY + bandTolerance }
        guard isGrid(grid) else { return nil }
        return .springBoard(labels: homeLabels, folder: HomeScreenAppIcon.fold(title.text))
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

    /// Whether `labels` form an icon grid: enough rows of several labels,
    /// all of them in at most `maxColumns` columns.
    static func isGrid(_ labels: [TapPoint]) -> Bool {
        let rows = bands(labels.map(\.tapY)).filter { $0.count >= minLabelsPerRow }
        guard rows.count >= minGridRows else { return false }
        let rowLabels = labels.filter { label in rows.contains { $0.contains(label.tapY) } }
        return bands(rowLabels.map(\.tapX)).count <= maxColumns
    }

    /// `values` grouped into bands of neighbours no more than `bandTolerance` apart.
    static func bands(_ values: [Double]) -> [[Double]] {
        var groups: [[Double]] = []
        for value in values.sorted() {
            if let last = groups.last?.last, value - last <= bandTolerance {
                groups[groups.count - 1].append(value)
            } else {
                groups.append([value])
            }
        }
        return groups
    }
}
