import Foundation

/// A real difference between two syncs; drives local notifications (never notify on a no-op refresh).
public enum SemesterChange: Hashable, Sendable {
    case sectionAdded(CourseSection)
    case sectionRemoved(CourseSection)
    case roomChanged(course: CourseCode, weekday: Weekday, from: String?, to: String?)
    case timeChanged(course: CourseCode, weekday: Weekday, fromStart: TimeOfDay, toStart: TimeOfDay)
    case gradePosted(Grade)
    case gpaChanged(from: Double?, to: Double?)
}

public enum ChangeDetector {
    public static func diff(old: SemesterSchedule?, new: SemesterSchedule) -> [SemesterChange] {
        guard let old else { return [] }
        var changes: [SemesterChange] = []
        let oldIDs = Set(old.sections.map(\.sessionID)), newIDs = Set(new.sections.map(\.sessionID))
        changes += new.sections.filter { !oldIDs.contains($0.sessionID) }.map(SemesterChange.sectionAdded)
        changes += old.sections.filter { !newIDs.contains($0.sessionID) }.map(SemesterChange.sectionRemoved)
        for meeting in new.meetings {
            let sameSlot = old.meetings.first { $0.courseCode == meeting.courseCode && $0.weekday == meeting.weekday }
            guard let previous = sameSlot else { continue }
            if previous.room != meeting.room {
                changes.append(.roomChanged(course: meeting.courseCode, weekday: meeting.weekday,
                                            from: previous.room, to: meeting.room))
            }
            if previous.start != meeting.start {
                changes.append(.timeChanged(course: meeting.courseCode, weekday: meeting.weekday,
                                            fromStart: previous.start, toStart: meeting.start))
            }
        }
        return changes
    }

    public static func diff(old: Transcript?, new: Transcript) -> [SemesterChange] {
        guard let old else { return [] }
        let oldGraded = Set(old.grades.filter { $0.letter != nil }.map(\.id))
        var changes = new.grades.filter { $0.letter != nil && !oldGraded.contains($0.id) }.map(SemesterChange.gradePosted)
        if old.cumulativeGPA != new.cumulativeGPA {
            changes.append(.gpaChanged(from: old.cumulativeGPA, to: new.cumulativeGPA))
        }
        return changes
    }
}
