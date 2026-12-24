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
// ABOUTME: Tests the Home Screen and folder recognizer behind Pocket's look-only check, on layouts measured from a real iPhone.
// ABOUTME: Strong matches only: a list, a tab bar or an app with a search field must never read as the Home Screen.

import XCTest
import HelperLib
@testable import mirroir_mcp

final class SpringBoardRecognizerTests: XCTestCase {

    /// The mirroring window height the layouts were measured in (iPhone, 24 Dec 2026).
    private let height = 779.0

    private func point(_ text: String, _ x: Double, _ y: Double) -> TapPoint {
        TapPoint(text: text, tapX: x, tapY: y, confidence: 0.95)
    }

    /// A Home Screen of folders: four columns, six rows, the Search pill above the Dock.
    private var homeScreen: [TapPoint] {
        let columns = [59.0, 137, 213, 290]
        let rows: [(Double, [String])] = [
            (172, ["Books", "Business", "Create", "Driving"]),
            (255, ["Finance", "Food", "Chat", "Health"]),
            (339, ["Home / Car", "Work", "Media", "Shopping"]),
            (423, ["Social", "System", "Travel", "Utilities"]),
            (471, ["Chrome", "Safari", "Calendar", "Google"]),
            (589, ["Weather", "Clients", "Tracker", "Notes"]),
        ]
        var elements = [point("9:07", 68, 64)]
        for (y, names) in rows {
            for (index, name) in names.enumerated() { elements.append(point(name, columns[index], y)) }
        }
        elements.append(point("Q Search", 176, 636))
        return elements
    }

    /// The Finance folder open over it: title at the top, three columns, no Search pill.
    private var financeFolder: [TapPoint] {
        let columns = [95.0, 175, 255]
        let rows: [(Double, [String])] = [
            (250, ["Bank", "Cash", "Brokerage"]),
            (340, ["Shop", "Payments", "Wallet"]),
            (430, ["Cards", "Credit Lock", "Bills"]),
        ]
        var elements = [point("Finance", 175, 150)]
        for (y, names) in rows {
            for (index, name) in names.enumerated() { elements.append(point(name, columns[index], y)) }
        }
        return elements
    }

    private var home: FrontApp? {
        SpringBoardRecognizer.classify(elements: homeScreen, windowHeight: height, previous: .unknown)
    }

    func testTheHomeScreenIsRecognizedFromNothing() {
        guard case .springBoard(let labels, let folder)? = home else { return XCTFail("not recognized") }
        XCTAssertNil(folder)
        XCTAssertTrue(labels.contains("finance"))
        XCTAssertFalse(labels.contains("q search"), "the pill is not an icon label")
    }

    func testWithoutTheSearchPillTheHomeGridIsNotEnough() {
        let noPill = homeScreen.filter { $0.text != "Q Search" }
        XCTAssertNil(SpringBoardRecognizer.classify(elements: noPill, windowHeight: height, previous: .unknown))
    }

    func testAListWithASearchFieldIsNotTheHomeScreen() {
        var list = (0..<10).map { point("Transaction \($0)", 180, 150 + Double($0) * 45) }
        list.append(point("Q Search", 176, 636))
        XCTAssertNil(SpringBoardRecognizer.classify(elements: list, windowHeight: height, previous: .unknown))
    }

    func testTextInMoreThanFourColumnsIsNotTheHomeScreen() {
        var wide = homeScreen
        wide.append(contentsOf: [point("12:00", 20, 300), point("Balance", 180, 300), point("Due", 330, 300)])
        XCTAssertNil(SpringBoardRecognizer.classify(elements: wide, windowHeight: height, previous: .unknown))
    }

    func testAFolderOpenedFromTheHomeScreenIsRecognized() {
        guard let home else { return XCTFail("home not recognized") }
        let folder = SpringBoardRecognizer.classify(elements: financeFolder, windowHeight: height, previous: home)
        guard case .springBoard(_, let name)? = folder else { return XCTFail("folder not recognized") }
        XCTAssertEqual(name, "finance")
        let swiped = SpringBoardRecognizer.classify(elements: financeFolder, windowHeight: height, previous: folder!)
        XCTAssertEqual(swiped, folder, "a second page of the same folder stays recognized")
    }

    func testAFolderIsNotRecognizedWithoutTheHomeScreenBeforeIt() {
        XCTAssertNil(SpringBoardRecognizer.classify(elements: financeFolder, windowHeight: height, previous: .unknown),
                     "an app with a title over a grid could look like a folder")
        XCTAssertNil(SpringBoardRecognizer.classify(elements: financeFolder, windowHeight: height,
                                                    previous: .app("Motive")))
    }

    /// Attack pass, 24 Dec 2026: a two-column list (merchant, date) over a bottom search bar.
    func testATwoColumnListWithASearchBarIsNotTheHomeScreen() {
        var list: [TapPoint] = []
        for row in 0..<8 {
            let y = 150 + Double(row) * 45
            list.append(point("Merchant \(row)", 60, y))
            list.append(point("Dec \(row + 1)", 300, y))
        }
        list.append(point("Q Search", 176, 636))
        XCTAssertNil(SpringBoardRecognizer.classify(elements: list, windowHeight: height, previous: .unknown))
    }

    /// Attack pass: columns that drift a little per row must not chain into four bands.
    func testDriftingColumnsAreNotAGrid() {
        var drift: [TapPoint] = []
        for row in 0..<6 {
            let shift = Double(row) * 18
            drift.append(point("Left", 60 + shift, 150 + Double(row) * 60))
            drift.append(point("Right", 220 + shift, 150 + Double(row) * 60))
        }
        drift.append(point("Q Search", 176, 636))
        XCTAssertNil(SpringBoardRecognizer.classify(elements: drift, windowHeight: height, previous: .unknown))
    }

    /// Attack pass: an open folder can only stay that folder, never turn into
    /// another Home label's screen (an app titled with its own name).
    func testAFolderCannotChainIntoAnotherTitle() {
        guard let home,
              let folder = SpringBoardRecognizer.classify(elements: financeFolder, windowHeight: height, previous: home)
        else { return XCTFail("not recognized") }
        var travel = financeFolder
        travel[0] = point("Travel", 175, 150)
        XCTAssertNil(SpringBoardRecognizer.classify(elements: travel, windowHeight: height, previous: folder))
    }

    func testAFolderWithTextOutsideItsThreeColumnsIsNot() {
        guard let home else { return XCTFail("home not recognized") }
        var tiles = financeFolder
        tiles.append(point("Balance", 330, 340))
        XCTAssertNil(SpringBoardRecognizer.classify(elements: tiles, windowHeight: height, previous: home))
    }

    /// Page 4 of the first folder tried on a phone (24 Dec 2026): text drawn in
    /// an icon sat 21 points from its label, which a cloud had shifted.
    func testTextInsideAnIconDoesNotAddAColumn() {
        guard let home else { return XCTFail("home not recognized") }
        let page = [
            point("Finance", 113, 223),
            point("@ Binance....", 246, 311), point("Exodus", 98, 312), point("Marcus", 174, 312), point(".US", 267, 329),
            point("Novi", 253, 398), point("< Afterpay", 168, 398), point("CoinMarketCap", 97, 398),
            point("Debit+", 251, 491), point("CoinPayments", 98, 520), point("4 cred.ai", 169, 520),
            point("Affirm Debit+", 252, 520),
        ]
        XCTAssertNotNil(SpringBoardRecognizer.classify(elements: page, windowHeight: height, previous: home))
    }

    func testAFolderTitleMustBeAHomeScreenLabel() {
        guard let home else { return XCTFail("home not recognized") }
        var other = financeFolder
        other[0] = point("Accounts", 175, 150)
        XCTAssertNil(SpringBoardRecognizer.classify(elements: other, windowHeight: height, previous: home))
    }
}
