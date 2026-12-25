import Foundation

// What a line that names a workout, a part of one, or nothing to do says.

extension PlanWords {
    static let days = [
        "mon": "Monday", "tue": "Tuesday", "wed": "Wednesday", "thu": "Thursday",
        "fri": "Friday", "sat": "Saturday", "sun": "Sunday",
    ]

    static func heading(
        _ text: String,
        _ line: PlanLine,
        _ reading: LineReading,
        _ names: ExerciseNames,
    ) -> Heading? {
        let timeless = text.replacing(/\s*\([^)]*\d\s*min[^)]*\)/.ignoresCase(), with: "")
        let reading = timeless == text ? reading : LineReading(timeless)
        let bare = timeless.trimmingCharacters(in: [" ", ":", "-", "."])
        let lowered = bare.lowercased()
        if lowered.contains(/^(?:.{0,20}\b)?(?:rest|off|recovery)(?: day)?$/),
           lowered.contains(/day|^(?:mon|tue|wed|thu|fri|sat|sun)/)
        {
            return .restDay
        }
        if isDate(lowered) || isCount(lowered) { return .date }
        if let match = bare.firstMatch(of: #/
            ^(?:workout|session|routine)\s*:\s*(.+)$
        /#.ignoresCase()),
            !LineReading(String(match.1)).hasNumbers
        {
            return .workout(capitalized(String(match.1)))
        }
        if let name = named(bare, reading) { return .workout(name) }
        guard !reading.hasNumbers else { return nil }
        if isTalkHeading(lowered) { return .talk }
        if isSection(lowered) { return .section }
        if isArea(lowered) { return .workout(capitalized(bare)) }
        let isName = names.match(reading.name) != nil
        guard !isName, !bare.isEmpty, bare.count <= 50 else { return nil }
        if line.isHeading {
            // A bold name alone with its numbers under it is an exercise; one with "#" is not.
            return line.original.hasPrefix("#") ? .workout(capitalized(bare)) : nil
        }
        // A greeting ends in a comma, a sentence in a stop.
        let isShort = bare.split(separator: " ").count <= 4
        if line.startsBlock, isShort, !line.isBulleted, let end = text.last, !",.!?".contains(end),
           reading.words.isEmpty
        {
            return line.number == 1 || text.hasSuffix(":") ? .workout(capitalized(bare)) : nil
        }
        return nil
    }

    /// "Day 1: Push", "Workout A - Lower body", "Monday", "Week 1 Day 2".
    static func named(_ text: String, _ reading: LineReading) -> String? {
        let day = #/
            ^(?:week\s*\d+\s*[,:-]?\s*)?(?:(?:day|workout|session)\s*(?:\d{1,2}|[a-g])\b|(mon|tue|
            wed|thu|fri|sat|sun)(?:s|nes|rs|ur)?(?:day)?s?\b)\s*(.*)$
        /#
        guard let match = text.firstMatch(of: day.ignoresCase()) else {
            // "Here's what I want you to do on Thursday:"
            if text.count > 20, text.count < 90,
               let last = text.lowercased().split(separator: " ").last,
               last.hasSuffix("day"), let name = days[String(last.prefix(3))]
            {
                return name
            }
            return nil
        }
        var after = String(match.2).trimmingCharacters(in: [" ", ":", "-", ",", ".", "(", ")", "|"])
        let whole = match.1.flatMap { days[$0.lowercased()] } ?? text
        if after.isEmpty { return capitalized(whole) }
        if LineReading(after).hasNumbers { return nil }
        after = capitalized(after)
        return after.count <= 40 ? after : whole
    }

    /// "Tuesday, December 1, 2026 at 6:02 PM", "12/1/26", "2026-12-01".
    static func isDate(_ text: String) -> Bool {
        text.contains(#/
            ^(?:[a-z]+day,?\s+)?(?:(?:jan|feb|mar|apr|may|jun|jul|aug|sep|oct|nov|
            dec)[a-z]*\.?\s+\d{1,2}\b(?!\s*x)|\d{1,2}\s+(?:jan|feb|mar|apr|may|jun|jul|aug|sep|oct|
            nov|dec)[a-z]*|\d{4}-\d\d-\d\d|\d{1,2}/\d{1,2}/\d{2,4})
        /#)
    }

    /// "Est. 68 min", "11 exercises": what an app's page says of a workout.
    static func isCount(_ text: String) -> Bool {
        text.contains(#/
            ^(?:est|estimated|duration|total\x20time|time|
            length)\b[^a-z]*(?:\w+[^a-z]*)?\d+\s*(?:-\s*\d+\s*)?min\w*$|^\d+\s*(?:exercises|
            movements)$
        /#)
    }

    /// "Mon: Squat 3x5, Bench 3x5" as its day and the rest.
    static func dayAndExercises(_ text: String) -> (day: String, rest: String)? {
        let day = /^(mon|tue|wed|thu|fri|sat|sun)(?:s|nes|rs|ur)?(?:day)?s?\b\s*[:-]?\s*(.*)$/
        guard !isDate(text.lowercased()), let match = text.firstMatch(of: day.ignoresCase()),
              LineReading(String(match.2)).hasScheme, let name = days[match.1.lowercased()]
        else { return nil }
        return (name, String(match.2))
    }

    static func isTalkHeading(_ text: String) -> Bool {
        text.contains(#/
            ^(?:(?:general|key|quick|training|important|coaching|form|extra|
            progress\w*)\s+)?(?:tips?|notes?|progression|guidelines?|how\x20to\x20progress|rules?|
            reminders?|nutrition|recovery|why\x20this\x20works|instructions|overview|schedule|
            equipment(?:\x20needed)?|goals?|cues|disclaimer)\b.{0,25}$
        /#)
    }

    static func isSection(_ text: String) -> Bool {
        text.contains(#/
            ^(?:(?:the|a|general|dynamic|quick|optional)\s+)?(?:warm[\x20-]?ups?|cool[\x20-]?downs?|
            main(?:\x20\w+)?|primary(?:\x20\w+)?|secondary(?:\x20\w+)?|accessor(?:y|
            ies)(?:\x20\w+)?|assistance(?:\x20\w+)?|finishers?|strength(?:\x20\w+)?|
            isolation(?:\x20\w+)?|compounds?(?:\x20\w+)?|exercises?|workout|the\x20workout|
            mobility\x20work|stretch(?:es|ing)|conditioning|block\x20\w+|part\x20\w+)(?:\s*\(.*\))?$
        /#)
    }

    /// "Push", "Leg day", "Upper body A", "Full body".
    static func isArea(_ text: String) -> Bool {
        text.contains(#/
            ^(?:heavy\x20|light\x20)?(?:push|pull|legs?|upper|lower|full[\x20-]?body|
            total[\x20-]?body|core|arms?|chest|back|shoulders?|glutes?|abs|cardio)(?:(?:\s*(?:and|&|
            /|,|\+)\s*)?\s*(?:body|day|workout|focus|biceps|triceps|chest|back|arms|shoulders|core|
            abs|legs|glutes|push|pull|\b[a-d]\b|\d))*(?:,?\s*\d+\x20min\w*)?$
        /#)
            // The commas here are the "Full body, rest 90 sec" kind.
            || text.contains(/^(?:full|upper|lower)[ -]?body(?:,.*rest.*)$/)
    }

    static func capitalized(_ text: String) -> String {
        let trimmed = text.trimmingCharacters(in: [" ", ":", "-", ",", "."])
        let named = trimmed.replacing(/,?\s*rest\b.*$/.ignoresCase(), with: "")
        return ExerciseList.createdName(from: named)
    }
}
