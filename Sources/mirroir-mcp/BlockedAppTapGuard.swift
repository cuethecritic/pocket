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
        front: FrontApp = .unknown, gate: OwnerGate = .shared
    ) -> String? {
        if let launcher = launcherRefusal(elements: elements, front: front) {
            return "The tap at (\(Int(point.x)), \(Int(point.y))) is on \(launcher), whose taps open apps "
                + "that carry no name to check against blockedApps. Open apps with launch_app. No input was sent."
        }
        let home = SpotlightDetector.isHomeScreenVisible(elements: elements, windowHeight: windowHeight)
        var inFolder = false
        if case .springBoard(_, let folder) = front { inFolder = folder != nil }
        guard home || inFolder || SpotlightDetector.isSpotlightVisible(elements: elements) else { return nil }
        if home, policy.restrictsApps || policy.hasGatedApps, let pill = SpotlightDetector.homeSearchPill(in: elements, windowHeight: windowHeight),
           Double(point.y) > pill.tapY + dockGapBelowPill {
            let rule = policy.driving != nil ? "driving mode's allowed apps" : "blockedApps and gatedApps"
            return "The tap at (\(Int(point.x)), \(Int(point.y))) lands in the Dock, whose icons carry no "
                + "name, so the app it opens cannot be checked against \(rule). "
                + "Open apps with launch_app. No input was sent."
        }
        for label in elements where label.text != CoreMLElementDetector.iconLabel && isOnIcon(point, of: label) {
            if home, policy.isFolder(label.text), case .allowed = policy.checkAppLaunch(label.text) { continue }
            if case .denied(let reason) = GateChecks.open(
                label.text.trimmingCharacters(in: .whitespaces), policy: policy, gate: gate) {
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
    /// `to`, when known, tells a full sideways swipe, which can clear a row.
    static func strokeRefusal(
        from: CGPoint, to: CGPoint? = nil, ctx: TargetContext, policy: PermissionPolicy
    ) -> String? {
        if let height = ctx.bridge.getWindowInfo()?.size.height,
           Double(from.y) <= LookOnlyGuard.edgeBand || Double(from.y) >= Double(height) - LookOnlyGuard.edgeBand {
            FrontAppTracker.shared.forget()
        }
        return refusal(target: .point(from), bridge: ctx.bridge, describer: ctx.ocrDescriber, policy: policy,
                       stroke: Stroke(to: to))
    }

    /// The refusal for a touch that begins at `point`: it may end there as a
    /// tap, so it is checked as one, or move from an edge and leave the app.
    static func beginRefusal(at point: CGPoint, ctx: TargetContext, policy: PermissionPolicy) -> String? {
        let refused = refusal(at: point, ctx: ctx, policy: policy)
        if let height = ctx.bridge.getWindowInfo()?.size.height,
           Double(point.y) <= LookOnlyGuard.edgeBand || Double(point.y) >= Double(height) - LookOnlyGuard.edgeBand {
            FrontAppTracker.shared.forget()
        }
        return refused
    }

    /// A press that moves before it lifts, and where to when that is known.
    struct Stroke {
        let to: CGPoint?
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
    ///
    /// A guarded word and a possible send in a message app ask the owner
    /// (`gate`) instead of refusing outright; the screen is read again after his
    /// yes, and a control that changed meanwhile is not tapped.
    static func refusal(
        target: Target, bridge: any WindowBridging, describer: any ScreenDescribing,
        policy: PermissionPolicy, front: FrontApp = FrontAppTracker.shared.current, gate: OwnerGate = .shared,
        stroke: Stroke? = nil
    ) -> String? {
        let askFirst = front.askFirstWords(policy), neverTap = GateChecks.guardedWords(policy, front: front)
        var named: GuardedTap?
        if case .label(let text) = target, TapStepPoint.parse(text) == nil,
           let refused = NeverTapGuard.refusal(
               text: text, neverTap: neverTap, askFirst: askFirst, app: front.name) {
            guard gate.isArmed else { return refused }
            named = GuardedTap(refusal: refused, question: GateChecks.wordQuestion(
                texts: [text], words: NeverTapGuard.matchedWords(in: text, words: neverTap + askFirst),
                app: front.name), shown: [])
        }
        guard let size = bridge.getWindowInfo()?.size else { return named?.refusal }
        guard let screen = describer.describe() else { return unreadableRefusal(reason: "no frame was captured") }
        if let reason = screen.unfitForSafetyCheck { return unreadableRefusal(reason: reason) }
        if SecretScreenGuard.showsPasscodeKeypad(screen.elements) {
            return SecretScreenGuard.tapRefusal
        }
        // A label that is not on the screen yet cannot be shown to the owner.
        guard let point = self.point(of: target, in: screen.elements) else { return named?.refusal }
        let guarded = guardedTap(at: point, elements: screen.elements, size: size, policy: policy, front: front, stroke: stroke)
        if let tap = guarded ?? named {
            let before = gate.questionsAsked
            if let stopped = gate.stop(tap.refusal, asking: tap.question) { return stopped }
            // A standing yes took no time; a click did, so what he saw must still be there.
            if gate.questionsAsked != before {
                guard let again = safeRead(describer), let now = self.point(of: target, in: again),
                      abs(now.x - point.x) <= samePlace, abs(now.y - point.y) <= samePlace,
                      guardedTap(at: point, elements: again, size: size, policy: policy, front: front,
                                 stroke: stroke)?.shown == guarded?.shown
                else { return changedRefusal }
            }
        }
        guard policy.restrictsApps || policy.hasGatedApps else { return nil }
        let before = gate.questionsAsked
        if let refused = refusal(at: point, elements: screen.elements, windowHeight: Double(size.height),
                                 policy: policy, front: front, gate: gate) { return refused }
        if gate.questionsAsked != before {
            guard let again = safeRead(describer),
                  iconNames(at: point, in: again) == iconNames(at: point, in: screen.elements)
            else { return changedRefusal }
        }
        return nil
    }

    /// How far, in points, a control may move between two reads and be the same one.
    static let samePlace: CGFloat = 8

    /// The screen read again after a question, or nil when it is not fit to act on.
    static func safeRead(_ describer: any ScreenDescribing) -> [TapPoint]? {
        guard let screen = describer.describe(), screen.unfitForSafetyCheck == nil,
              !SecretScreenGuard.showsPasscodeKeypad(screen.elements) else { return nil }
        return screen.elements
    }

    /// The labels whose icon is under `point`.
    static func iconNames(at point: CGPoint, in elements: [TapPoint]) -> [String] {
        elements.filter { $0.text != CoreMLElementDetector.iconLabel && isOnIcon(point, of: $0) }
            .map { AppNameKey.key($0.text) }.sorted()
    }

    /// A tap the owner is asked about: what refuses it without him, the
    /// question, and the text that must still be there after his yes.
    struct GuardedTap {
        let refusal: String
        let question: GateQuestion
        let shown: [String]
    }

    /// `text` as it is compared between two reads: any case, no spaces.
    static func comparable(_ text: String) -> String {
        text.lowercased().filter { !$0.isWhitespace }
    }

    /// Why a tap (or, with `stroke`, a press that moves) at `point` on the
    /// screen `elements` show needs the owner: a possible send in a message app
    /// first, since a draft may hold any word; then a full swipe over a row;
    /// then every guarded word it may land on; then a mail app's control with no
    /// text, which may be its bin. Nil when none.
    static func guardedTap(
        at point: CGPoint, elements: [TapPoint], size: CGSize, policy: PermissionPolicy, front: FrontApp,
        stroke: Stroke? = nil
    ) -> GuardedTap? {
        let row = GateChecks.inReadingOrder(elements)
            .filter { abs($0.tapY - Double(point.y)) <= GateChecks.rowReach }.map(\.text)
        // A stroke that ends near its start is a tap.
        let moves = stroke?.to.map { hypot($0.x - point.x, $0.y - point.y) >= GateChecks.tapStroke } ?? false
        if !moves, GateChecks.maySend(at: point, elements: elements, windowSize: size, front: front) {
            let app = front.name ?? GateChecks.unnamedApp
            let header = GateChecks.header(elements, windowHeight: Double(size.height)).map(\.text)
            return GuardedTap(
                refusal: GateChecks.sendText(app: app),
                question: GateChecks.sendQuestion(
                    app: app, at: point, elements: elements, windowHeight: Double(size.height)),
                shown: (header + row).map(comparable))
        }
        if let app = front.name {
            if let to = stroke?.to, GateChecks.maySwipeAway(from: point, to: to, width: size.width, front: front) {
                return GuardedTap(
                    refusal: "In \(app), a full sideways swipe can archive or delete a row, and only the owner "
                        + "allows that. No input was sent. " + AgentInstruction.waitForUser,
                    question: GateChecks.swipeQuestion(app: app, row: row.joined(separator: " ")),
                    shown: row.map(comparable))
            }
        }
        let neverTap = GateChecks.guardedWords(policy, front: front), askFirst = front.askFirstWords(policy)
        var reason: String?
        var texts: [String] = [], words: [String] = []
        for element in NeverTapGuard.candidates(at: point, in: elements) where !texts.contains(element.text) {
            guard let refused = NeverTapGuard.refusal(
                at: point, elements: [element], neverTap: neverTap, askFirst: askFirst, app: front.name)
            else { continue }
            reason = reason ?? refused
            texts.append(element.text)
            words += NeverTapGuard.matchedWords(in: element.text, words: neverTap + askFirst)
        }
        guard let reason else {
            guard !moves, let app = front.name,
                  GateChecks.mayBeBin(at: point, elements: elements, windowSize: size, front: front) else { return nil }
            return GuardedTap(
                refusal: "In \(app), this control shows no text and may delete, and only the owner allows that. "
                    + "No input was sent. " + AgentInstruction.waitForUser,
                question: GateChecks.binQuestion(app: app), shown: row.map(comparable))
        }
        return GuardedTap(refusal: reason, question: GateChecks.wordQuestion(texts: texts, words: words, app: front.name),
                          shown: texts.map(comparable))
    }

    /// Where a tap at `target` lands on the screen `elements` show, or nil when
    /// the label it names is not there.
    static func point(of target: Target, in elements: [TapPoint]) -> CGPoint? {
        switch target {
        case .point(let given): return given
        case .label(let text):
            if let given = TapStepPoint.parse(text) { return CGPoint(x: given.x, y: given.y) }
            return ElementMatcher.findMatch(label: text, in: elements)
                .map { CGPoint(x: $0.element.tapX, y: $0.element.tapY) }
        }
    }

    /// What is said when the owner allowed one thing and the screen shows another.
    static let changedRefusal = "The owner allowed it, but the screen changed while he was asked, so nothing was "
        + "sent. Describe the screen and try again; he is asked again."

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
        in elements: [TapPoint], windowHeight: Double, policy: PermissionPolicy,
        gate: OwnerGate = .shared, asks: Bool = true
    ) -> (app: String, reason: String)? {
        guard policy.restrictsApps || policy.hasGatedApps else { return nil }
        let names = returnCandidates(in: elements, windowHeight: windowHeight)
        // Pocket m1: a top result that cannot be read clears nothing. iOS 27 can
        // show it with no heading, so any Spotlight with no name read counts;
        // Return on an empty Spotlight does nothing, so refusing it costs nothing.
        if names.isEmpty, SpotlightDetector.isSpotlightVisible(elements: elements) {
            return ("Spotlight's top result", "It could not be read, so it cannot be checked against blockedApps.")
        }
        for name in names {
            if case .denied(let reason) = GateChecks.open(name, policy: policy, gate: gate, asks: asks) { return (name, reason) }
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
        policy: PermissionPolicy, typed: String? = nil, chord: [String] = [],
        front: FrontApp = FrontAppTracker.shared.current, gate: OwnerGate = .shared
    ) -> String? {
        guard let height = bridge.getWindowInfo()?.size.height else { return nil }
        guard let screen = describer.describe() else {
            return SecretScreenGuard.unreadableRefusal(reason: "no frame was captured")
        }
        if let reason = screen.unfitForSafetyCheck { return SecretScreenGuard.unreadableRefusal(reason: reason) }
        if SecretScreenGuard.showsSecretEntry(screen.elements) { return SecretScreenGuard.keyRefusal }
        let app = front.name ?? GateChecks.unnamedApp
        let inMessages = PermissionPolicy.isMessageApp(app) || PermissionPolicy.holdsChat(app)
        let composingElsewhere = !inMessages && GateChecks.isComposing(screen.elements)
        let returnSends = pressesReturn && (composingElsewhere || PermissionPolicy.returnMaySend(app))
        if returnSends || ((inMessages || composingElsewhere) && GateChecks.maySendChord(chord)) {
            let question = GateChecks.sendQuestion(app: app, at: nil, elements: screen.elements,
                                                   windowHeight: Double(height), typed: typed)
            if let stopped = gate.stop(GateChecks.sendText(app: app), asking: question) { return stopped }
            let who: ([TapPoint]) -> [String] = {
                GateChecks.header($0, windowHeight: Double(height)).map { comparable($0.text) }
            }
            guard let again = safeRead(describer), !SecretScreenGuard.showsSecretEntry(again),
                  who(again) == who(screen.elements) else { return changedRefusal }
        }
        guard pressesReturn, policy.restrictsApps || policy.hasGatedApps else { return nil }
        let before = gate.questionsAsked
        guard let refused = refusedTopHit(in: screen.elements, windowHeight: Double(height), policy: policy, gate: gate)
        else {
            guard gate.questionsAsked != before else { return nil }
            guard let again = safeRead(describer),
                  returnCandidates(in: again, windowHeight: Double(height))
                    == returnCandidates(in: screen.elements, windowHeight: Double(height)) else { return changedRefusal }
            return nil
        }
        return "Return would open Spotlight's top result, '\(refused.app)'. \(refused.reason) No input was sent."
    }

    /// Whether `point` is inside the icon above `label`, or on the label.
    static func isOnIcon(_ point: CGPoint, of label: TapPoint) -> Bool {
        abs(Double(point.x) - label.tapX) <= iconHalfWidth
            && (label.tapY - iconReach ... label.tapY + labelSlack).contains(Double(point.y))
    }
}
