import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

/// The type ramp.
///
/// Every style scales with Dynamic Type: it is built on a `Font.TextStyle`, or, when the design
/// asks for a size between two styles, scaled relative to one. A fixed point size would
/// silently opt the whole app out of accessibility sizing.
extension Font {
    public static let ppCaption = Font.system(.caption)
    /// A day's number in a calendar square: SF Mono at the caption's size.
    public static let ppCaptionNumber = Font.system(.caption, design: .monospaced)
    public static let ppButton = Font.system(.body, weight: .semibold)
    /// The primary key's label, such as Start's.
    public static let ppPrimaryKey = Font.system(.title3, weight: .semibold)
    /// A row's name, such as an exercise's.
    public static let ppRowTitle = Font.system(.body, weight: .semibold)
    /// The line under a row's name.
    public static let ppRowDetail = Font.system(.subheadline)
    /// A screen's title collapsed into its bar: SF Mono, as the screen title is, at the weight
    /// of the system's inline title and a step under its size, so a long name fits the bar on
    /// two lines.
    public static let ppInlineTitle = Font.system(
        .subheadline,
        design: .monospaced,
        weight: .semibold,
    )
    /// The system's own inline bar title, SF Pro, for one drawn by hand where the bar's would
    /// drop out (`BarSearchField`'s title).
    public static let ppBarTitle = Font.system(.headline)
    /// The numbers in a row's detail line: SF Mono at the detail's size.
    public static let ppRowDetailNumber = Font.system(.subheadline, design: .monospaced)
    /// The numbers in a value at the row title's size and weight: SF Mono.
    public static let ppRowTitleNumber = Font.system(.body, design: .monospaced, weight: .semibold)
    /// The current exercise's name, grown from `ppRowTitle`.
    public static let ppCurrentTitle = Font.system(.title, weight: .semibold)
    /// The current exercise's caption line, "Set 1 of 3" and "next rest 1:00": SF Mono, as
    /// numbers are, a step under the row's name.
    public static let ppCurrentProgress = Font.system(
        .subheadline,
        design: .monospaced,
        weight: .medium,
    )
    /// What a large figure counts, under it: "reps", "lb/side", "rest".
    public static let ppFigureCaption = Font.system(.body)
    /// An exercise's note, the person's own words: plain body text, unweighted.
    public static let ppNote = Font.system(.body)
    /// A number on a key, such as +15 s's: SF Mono at the key's size and weight.
    public static let ppPrimaryKeyNumber = Font.system(
        .title3,
        design: .monospaced,
        weight: .semibold,
    )
    /// A workout's time and heart rate on their buttons in the bar: SF Mono, so the digits hold
    /// still as they tick.
    public static let ppWorkoutTime = ppRowTitleNumber
    /// A place in the drawer, Workouts or a workout under it: one font for all, so none reads as
    /// a heading over the others.
    public static let ppDrawerItem = Font.system(.body, weight: .medium)
    /// A workout's name in a list of workouts: SF Pro, as the name can't be edited there, the
    /// drawer's font, so a row reads the same in both.
    public static let ppWorkoutName = ppDrawerItem
    /// A card's name over its rows (`RowCard`), such as a subroutine's over its workouts, between
    /// their names and the screen's title.
    static let ppCardName = Font.system(.title3, weight: .semibold)
    /// A workout's length beside its name in a list, "35 min": the name's size, unweighted, its
    /// number in SF Mono.
    public static let ppWorkoutLength = Font.system(.body)
    public static let ppWorkoutLengthNumber = Font.system(.body, design: .monospaced)
    /// Each "+" of the "++" that pops off the key as a workout finishes: SF Mono, as numbers
    /// are, at the title style's 28 pt.
    public static let ppFinishBurst = Font.system(.title, design: .monospaced, weight: .bold)
    /// A floating button's icon, such as Add exercise's +.
    public static let ppFloatingIcon = Font.system(.title2, weight: .semibold)
    /// A glass bar button's glyph, such as search's magnifying glass and Close's X, at the
    /// weight the bar's own Close draws.
    public static let ppBarGlyph = Font.system(.body, weight: .medium)
    /// A checklist row's circle and check.
    public static let ppCheckMark = Font.system(.title3)
    /// The ++ mark: monospaced so the two pluses read as one glyph.
    public static let ppMark = Font.system(.title2, design: .monospaced, weight: .bold)
}

extension View {
    /// The screen title: SF Mono, 24pt bold, so a title that can be edited reads as typed text.
    ///
    /// It wraps as the title's text view does, so a name keeps its lines where one takes the
    /// other's place. A `Text` otherwise sends a word down to keep its last line from being
    /// short, and typesetting as Japanese is the one public way to stop it; line heights stay.
    public func ppScreenTitleFont() -> some View {
        modifier(ScreenTitleFont(design: .monospaced))
            .typesettingLanguage(.init(languageCode: .japanese))
    }

    /// A title that can't be edited, such as the drawer's or the Workouts screen's: the screen
    /// title's size and weight in SF Pro, as it is a name, not typed text.
    public func ppFixedTitleFont() -> some View {
        modifier(ScreenTitleFont(design: .default))
    }

    /// The "++" over a `NoticeScreen`'s title: SF Mono bold, 44 pt at the default size, well over
    /// the title, between `largeTitle` and the next step and scaling as `largeTitle` does.
    func ppNoticeMarkFont() -> some View {
        modifier(NoticeMarkFont())
    }
}

private struct NoticeMarkFont: ViewModifier {
    @ScaledMetric(relativeTo: .largeTitle) private var size: CGFloat = 44

    func body(content: Content) -> some View {
        content.font(.system(size: size, weight: .bold, design: .monospaced))
    }
}

/// The screen title's size: 24pt, between `title2` and `title`, scaling as `title2` does. Read
/// with `@ScaledMetric(relativeTo: ScreenTitle.textStyle) var size = ScreenTitle.size`.
enum ScreenTitle {
    static let size: CGFloat = 24
    static let textStyle = Font.TextStyle.title2
    /// How far the title's `_` sits below the font's own underscore, so it reads as a cursor
    /// under the letter rather than a typed character: just past the tails of g, p, and y.
    /// Scaled with the title.
    static let cursorDrop: CGFloat = 4.5

    #if canImport(UIKit)
    /// The title's font at `size`, for the UIKit views that draw it.
    static func uiFont(ofSize size: CGFloat) -> UIFont {
        .monospacedSystemFont(ofSize: size, weight: .bold)
    }
    #endif
}

/// The current exercise's large figures and a rest's countdown: bold SF Mono, 76 pt at the default
/// size, so two three-digit numbers fit side by side in a phone's text column, each in its half
/// (Dave's pick of the side-by-side layout, 2026-11-19). Scales as `largeTitle` does. Read with
/// `@ScaledMetric(relativeTo: CurrentFigure.textStyle) var size = CurrentFigure.size`.
enum CurrentFigure {
    static let size: CGFloat = 76
    static let textStyle = Font.TextStyle.largeTitle
    /// How far a figure's digits are drawn left of the column's edge, against their size: the
    /// side bearing of SF Mono's bold digits, so their left edge lines up with the name's.
    static let bearing: CGFloat = 0.06
}

private struct ScreenTitleFont: ViewModifier {
    let design: Font.Design
    @ScaledMetric(relativeTo: ScreenTitle.textStyle) private var size = ScreenTitle.size

    func body(content: Content) -> some View {
        content
            .font(.system(size: size, weight: .bold, design: design))
    }
}
