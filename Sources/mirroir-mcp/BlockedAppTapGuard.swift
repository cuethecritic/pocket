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
// ABOUTME: Checks every tap and key before it is sent: a readable screen, no passcode or password prompt, no never-tap word,
// ABOUTME: and no icon (or Spotlight Return) of an app blockedApps names. launch_app checks blockedApps by name.

import CoreGraphics
import Foundation
import HelperLib

/// Checks a tap point against the app icons a screen shows. An icon on a
/// Home Screen page or a Spotlight tile has its name label right below it;
/// a point inside that icon, or on the label, opens the app. When the app is
/// in `blockedApps`, the tap is refused before any input is sent.
///
/// Only labelled icons can be read: Dock icons, folders, the App Library and
/// App Switcher cards carry no name under them, so a tap there is not checked
/// against `blockedApps`. While driving, a tap in the Dock is refused outright,
/// since only listed apps may open and a Dock icon cannot be named.
enum BlockedAppTapGuard {

    /// Widest horizontal offset, in points, between a tap and the center of the
    /// label under the icon it lands on (icons are about 64pt wide).
    static let iconHalfWidth = 40.0

    /// How far above its label's center an icon reaches, in points.
    static let iconReach = 90.0

    /// How far below its label's center a tap still lands on the label.
    static let labelSlack = 15.0

    /// How far below the search pill's center the Dock begins, in points:
    /// past the pill's own lower half (XR: pill at 784, Dock icons from 812).
    static let dockGapBelowPill = 20.0


    /// The refusal for a tap at `point` on the screen `elements` show, or nil
    /// when it lands on no labelled icon of a blocked app. The Home Screen, a
    /// folder Pocket recognized (`front`) and Spotlight show app icons with
    /// their names; a Dock tap is refused while apps are restricted, since its
    /// icons carry none.
    static func refusal(
        at point: CGPoint, elements: [TapPoint], windowHeight: Double, policy: PermissionPolicy,
        front: FrontApp = .unknown
    ) -> String? {
        if let launcher = launcherRefusal(elements: elements, front: front) {
            return "The tap at (\(Int(point.x)), \(Int(point.y))) is on \(launcher), whose taps open apps "
                + "that carry no name to check against blockedApps. Open apps with launch_app. No input was sent."
        }
        let home = SpotlightDetector.isHomeScreenVisible(elements: elements, windowHeight: windowHeight)
        var inFolder = false
        if case .springBoard(_, let folder) = front { inFolder = folder != nil }
        guard home || inFolder || SpotlightDetector.isSpotlightVisible(elements: elements) else { return nil }
        if home, policy.restrictsApps, let pill = SpotlightDetector.homeSearchPill(in: elements, windowHeight: windowHeight),
           Double(point.y) > pill.tapY + dockGapBelowPill {
            let rule = policy.driving != nil ? "driving mode's allowed apps" : "blockedApps"
            return "The tap at (\(Int(point.x)), \(Int(point.y))) lands in the Dock, whose icons carry no "
                + "name, so the app it opens cannot be checked against \(rule). "
                + "Open apps with launch_app. No input was sent."
        }
        for label in elements where label.text != CoreMLElementDetector.iconLabel && isOnIcon(point, of: label) {
            if case .denied(let reason) = policy.checkAppLaunch(label.text.trimmingCharacters(in: .whitespaces)) {
                return "The tap at (\(Int(point.x)), \(Int(point.y))) lands on the '\(label.text)' icon. \(reason)"
            }
        }
        return nil
    }

    /// The screen whose taps open an app with no name to check, or nil: the
    /// App Library, Notification Center or the Lock Screen's notifications
    /// (`## App Launchers` in system-phrases.md), and the Shortcuts app, whose
    /// run buttons can open any app (Pocket m2).
    static func launcherRefusal(elements: [TapPoint], front: FrontApp) -> String? {
        if let name = front.name, PermissionPolicy.appNamesClose(name, "Shortcuts") { return "the Shortcuts app" }
        let phrases = SystemPhrases.live.phrases(.appLaunchers)
        for element in elements {
            let text = SystemPhrases.fold(element.text)
            if let phrase = phrases.first(where: { SystemPhrases.matches(text, pattern: $0) }) {
                return "a screen showing '\(phrase)'"
            }
        }
        return nil
    }

    /// The refusal for a tap at `point` on `ctx`'s screen right now. Reads the
    /// screen only when `policy` can refuse an app, and refuses when it cannot.
    static func refusal(at point: CGPoint, ctx: TargetContext, policy: PermissionPolicy) -> String? {
        refusal(target: .point(point), bridge: ctx.bridge, describer: ctx.ocrDescriber, policy: policy)
    }

    /// The refusal for a swipe or drag starting at `from`. Its first touch
    /// lands where it starts: a short one is a tap, and a sideways one on a
    /// list row can fire the row's full-swipe action, so the start is checked
    /// as a tap is. A stroke from the top or bottom edge can leave the app
    /// (Home, Notification Center), so the app in front is forgotten first.
    static func strokeRefusal(from: CGPoint, ctx: TargetContext, policy: PermissionPolicy) -> String? {
        if let height = ctx.bridge.getWindowInfo()?.size.height,
           Double(from.y) <= LookOnlyGuard.edgeBand || Double(from.y) >= Double(height) - LookOnlyGuard.edgeBand {
            FrontAppTracker.shared.forget()
        }
        return refusal(at: from, ctx: ctx, policy: policy)
    }

    /// What a tap aims at: a point, or the screen text a step names.
    enum Target {
        case point(CGPoint)
        case label(String)
    }

    /// The refusal for a tap at `target` on the screen `describer` reads now.
    /// Every tap is checked, in this order: the screen must read (a read that
    /// fails or times out clears nothing); a passcode keypad is never tapped
    /// (`SecretScreenGuard`); the text under the point, or the label a step
    /// names, must hold no never-tap word, nor an ask-first word of the app in
    /// front (`NeverTapGuard`); then the tap must not open an app `policy`
    /// refuses. A label is found the way a tap step finds it (`ElementMatcher`).
    /// Nil when there is no window to tap.
    static func refusal(
        target: Target, bridge: any WindowBridging, describer: any ScreenDescribing,
        policy: PermissionPolicy, front: FrontApp = FrontAppTracker.shared.current
    ) -> String? {
        let askFirst = front.askFirstWords(policy)
        if case .label(let text) = target, TapStepPoint.parse(text) == nil,
           let refused = NeverTapGuard.refusal(
               text: text, neverTap: policy.neverTapWords,
               askFirst: askFirst, app: front.name) {
            return refused
        }
        guard let height = bridge.getWindowInfo()?.size.height else { return nil }
        guard let screen = describer.describe() else { return unreadableRefusal(reason: "no frame was captured") }
        if let reason = screen.unfitForSafetyCheck { return unreadableRefusal(reason: reason) }
        if SecretScreenGuard.showsPasscodeKeypad(screen.elements) {
            return SecretScreenGuard.tapRefusal
        }
        let point: CGPoint
        switch target {
        case .point(let given): point = given
        case .label(let text):
            if let given = TapStepPoint.parse(text) {
                point = CGPoint(x: given.x, y: given.y)
            } else if let match = ElementMatcher.findMatch(label: text, in: screen.elements) {
                point = CGPoint(x: match.element.tapX, y: match.element.tapY)
            } else {
                return nil
            }
        }
        if let refused = NeverTapGuard.refusal(
            at: point, elements: screen.elements, neverTap: policy.neverTapWords,
            askFirst: askFirst, app: front.name) {
            return refused
        }
        guard policy.restrictsApps else { return nil }
        return refusal(at: point, elements: screen.elements, windowHeight: Double(height), policy: policy, front: front)
    }

    /// The refusal for a tap whose screen could not be read for `reason`.
    static func unreadableRefusal(reason: String) -> String {
        "The screen could not be read (\(reason)), so the tap cannot be checked against the never-tap "
            + "words and blockedApps. No input was sent. Retry once the screen reads (describe_screen)."
    }

    /// The names of the app Return could open from the Spotlight `elements`
    /// show: those the search field's completion holds, and the top result's
    /// tile. The completion names the app in the iPhone's language when the
    /// query does not ("Wallet — Portefeuille" on a French iPhone), so the typed
    /// name and the shown one are both checked. iOS 27 can show the top result
    /// with no heading above it (iPhone 16, 2026-12-05: "Wallet — Portefeuille"
    /// over the Portefeuille tile), so the field and the first tile count
    /// without one. Empty when Spotlight holds no query.
    static func returnCandidates(in elements: [TapPoint], windowHeight: Double) -> [String] {
        let completion = elements
            .filter { SpotlightDetector.isInSearchFieldBand($0.tapY, windowHeight: windowHeight) }
            .lazy.compactMap { SpotlightDetector.completionNames($0.text) }
            .first
        guard completion != nil || SpotlightDetector.holdsQuery(elements: elements) else { return [] }
        let tile = SpotlightAppTile.topHit(in: elements) ?? SpotlightAppTile.firstTile(in: elements)
        return (completion ?? []) + [tile?.text].compactMap { $0 }
    }

    /// The app Return would open from the Spotlight `elements` show, and why
    /// `policy` refuses it: the first of `returnCandidates` it refuses. Nil when
    /// Spotlight holds no query or every candidate may open. Return opens the
    /// top result whatever was typed, so every name it shows under is checked.
    static func refusedTopHit(
        in elements: [TapPoint], windowHeight: Double, policy: PermissionPolicy
    ) -> (app: String, reason: String)? {
        guard policy.restrictsApps else { return nil }
        let names = returnCandidates(in: elements, windowHeight: windowHeight)
        // Pocket m1: a top result that cannot be read clears nothing. iOS 27 can
        // show it with no heading, so any Spotlight with no name read counts;
        // Return on an empty Spotlight does nothing, so refusing it costs nothing.
        if names.isEmpty, SpotlightDetector.isSpotlightVisible(elements: elements) {
            return ("Spotlight's top result", "It could not be read, so it cannot be checked against blockedApps.")
        }
        for name in names {
            if case .denied(let reason) = policy.checkAppLaunch(name) { return (name, reason) }
        }
        return nil
    }

    /// The keycodes that submit Spotlight's query: Return (kVK_Return) and the
    /// keypad's Enter (kVK_ANSI_KeypadEnter).
    static let returnKeycodes: Set<UInt16> = [0x24, 0x4C]

    /// Whether pressing `key`, with any modifiers, presses Return: its name
    /// ("return") or a single character typed with that key ("\n", "\r").
    static func pressesReturn(key: String) -> Bool {
        if let code = AppleScriptKeyMap.keyCode(for: key) { return returnKeycodes.contains(code) }
        guard key.count == 1, let char = key.first, let mapping = CGKeyMap.lookup(char) else { return false }
        return returnKeycodes.contains(mapping.keycode)
    }

    /// Whether typing `text` presses Return somewhere in it.
    static func typesReturn(_ text: String) -> Bool {
        text.contains { char in CGKeyMap.lookup(char).map { returnKeycodes.contains($0.keycode) } ?? false }
    }

    /// The refusal for typing or a key press on the screen `describer` reads
    /// now. Keys are never sent to a passcode or password prompt
    /// (`SecretScreenGuard`), so the screen is read first and a read that
    /// fails refuses the input. When the input presses Return and Spotlight
    /// shows a top hit `policy` refuses, it is refused too. Nil when there is
    /// no window.
    static func keyInputRefusal(
        pressesReturn: Bool, bridge: any WindowBridging, describer: any ScreenDescribing,
        policy: PermissionPolicy
    ) -> String? {
        guard let height = bridge.getWindowInfo()?.size.height else { return nil }
        guard let screen = describer.describe() else {
            return SecretScreenGuard.unreadableRefusal(reason: "no frame was captured")
        }
        if let reason = screen.unfitForSafetyCheck { return SecretScreenGuard.unreadableRefusal(reason: reason) }
        if SecretScreenGuard.showsSecretEntry(screen.elements) { return SecretScreenGuard.keyRefusal }
        guard pressesReturn, policy.restrictsApps,
              let refused = refusedTopHit(in: screen.elements, windowHeight: Double(height), policy: policy)
        else { return nil }
        return "Return would open Spotlight's top result, '\(refused.app)'. \(refused.reason) No input was sent."
    }

    /// Whether `point` is inside the icon above `label`, or on the label.
    static func isOnIcon(_ point: CGPoint, of label: TapPoint) -> Bool {
        abs(Double(point.x) - label.tapX) <= iconHalfWidth
            && (label.tapY - iconReach ... label.tapY + labelSlack).contains(Double(point.y))
    }
}
