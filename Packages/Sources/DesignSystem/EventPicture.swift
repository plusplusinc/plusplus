#if os(iOS)
import SwiftUI

/// A workout as its event in Calendar's day: a line for each hour around it, its hour leading, and
/// its name over them on a block of its calendar's color, as tall as it is long but never shorter
/// than its name, which wraps. VoiceOver reads its name, then its day and times.
public struct EventPicture: View {
    private let name: String
    private let start: Date
    private let end: Date
    private let color: Color.Resolved

    @Environment(\.calendar) private var calendar
    @ScaledMetric(relativeTo: .caption) private var hourHeight: CGFloat = 52
    @ScaledMetric(relativeTo: .caption) private var labelWidth: CGFloat = 40
    @ScaledMetric(relativeTo: .caption) private var labelHeight: CGFloat = 16

    /// How much of its color the block has, over the ground.
    private static let tint = 0.2
    private static let lineHeight: CGFloat = 0.5

    public init(name: String, start: Date, end: Date, color: Color.Resolved) {
        self.name = name
        self.start = start
        self.end = end
        self.color = color
    }

    public var body: some View {
        let first = calendar.dateInterval(of: .hour, for: start)?.start ?? start
        let hours = max(1, Int((end.timeIntervalSince(first) / 3600).rounded(.up)))
        ZStack(alignment: .topLeading) {
            VStack(spacing: 0) {
                ForEach(0 ... hours, id: \.self) { hour in
                    line(at: first.addingTimeInterval(Double(hour) * 3600))
                        .frame(height: hour == hours ? labelHeight : hourHeight, alignment: .top)
                }
            }
            block
                .padding(.leading, labelWidth + Spacing.sm + Spacing.xs)
                .padding(.trailing, Spacing.sm)
                // Clear of its first line, which is centered on the hour's label.
                .padding(.top, labelHeight / 2 + 1 + height(of: start.timeIntervalSince(first)))
        }
        .padding(.leading, Spacing.sm + Spacing.xs)
        .padding(.vertical, Spacing.sm + Spacing.xs)
        .background(Color.pp(.background), in: .rect(cornerRadius: Radius.key))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(name)
        .accessibilityValue(
            (start ..< end).formatted(.interval.weekday(.wide).month().day().hour().minute()),
        )
    }

    private func height(of time: TimeInterval) -> CGFloat {
        hourHeight * time / 3600
    }

    private func line(at hour: Date) -> some View {
        HStack(spacing: Spacing.sm) {
            Text(hour, format: .dateTime.hour())
                .font(.ppCaption)
                .foregroundStyle(.pp(.textSecondary))
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                .frame(width: labelWidth, height: labelHeight, alignment: .leading)
            Color.pp(.separator)
                .frame(height: Self.lineHeight)
        }
    }

    private var block: some View {
        Text(name)
            .font(.ppCaption.weight(.semibold))
            .foregroundStyle(ReadableTint(
                color: color,
                on: .background,
                tinted: Self.tint,
                by: 4.5,
            ))
            .fixedSize(horizontal: false, vertical: true)
            .padding(.vertical, Spacing.xs)
            .padding(.leading, Spacing.sm + Spacing.xxs)
            .padding(.trailing, Spacing.sm)
            .frame(
                maxWidth: .infinity,
                // Clear of the line it ends at.
                minHeight: height(of: end.timeIntervalSince(start)) - 2,
                alignment: .topLeading,
            )
            .background {
                HStack(spacing: 0) {
                    Color(color).frame(width: 3)
                    Color(color).opacity(Self.tint)
                }
                .clipShape(.rect(cornerRadius: Radius.tag))
            }
    }
}

#Preview {
    let start = Date(timeIntervalSinceReferenceDate: 820_404_000)
    VStack(spacing: Spacing.sm) {
        EventPicture(
            name: "Don\u{2019}t feel like an old man yet",
            start: start,
            end: start.addingTimeInterval(30 * 60),
            color: Color.Resolved(red: 0.27, green: 0.82, blue: 0.49),
        )
        EventPicture(
            name: "Upper body push with the long warm-up, then accessories",
            start: start.addingTimeInterval(15 * 60),
            end: start.addingTimeInterval(75 * 60),
            color: Color.Resolved(red: 0.1, green: 0.4, blue: 0.9),
        )
    }
    .padding(Spacing.sm)
    .valueRowFill()
    .padding(Spacing.md)
    .frame(maxHeight: .infinity)
    .sheetGround()
}
#endif
