import ActivityKit
import SwiftUI
import WidgetKit
import UnioDesignSystem
import UnioLiveActivity

struct LectureLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: LectureActivityAttributes.self) { context in
            LectureLockScreenView(attributes: context.attributes, state: context.state)
                .activityBackgroundTint(UnioColor.brandDeep.opacity(0.85))
                .activitySystemActionForegroundColor(.white)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Label(context.attributes.courseCode, systemImage: context.state.isOnline ? "video.fill" : "building.2.fill")
                        .font(.caption.bold())
                }
                DynamicIslandExpandedRegion(.trailing) {
                    TimerLabel(state: context.state).font(.title3.monospacedDigit().bold())
                }
                DynamicIslandExpandedRegion(.bottom) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(context.attributes.courseTitle).font(.headline).lineLimit(1)
                        ProgressView(timerInterval: context.state.start...context.state.end, countsDown: false) { EmptyView() } currentValueLabel: { EmptyView() }
                            .tint(UnioColor.accent)
                        HStack {
                            if let room = context.state.room { Text(room).font(.caption) }
                            Spacer()
                            if let url = context.state.meetURL {
                                Link(destination: url) { Label("انضم", systemImage: "video.fill").font(.caption.bold()) }
                            }
                        }
                    }
                }
            } compactLeading: {
                Text(context.attributes.courseCode).font(.caption2.bold()).foregroundStyle(UnioColor.accent)
            } compactTrailing: {
                TimerLabel(state: context.state).font(.caption2.monospacedDigit()).frame(maxWidth: 52)
            } minimal: {
                Image(systemName: context.state.isOnline ? "video.fill" : "book.fill").foregroundStyle(UnioColor.accent)
            }
            .widgetURL(context.state.meetURL)
            .keylineTint(UnioColor.accent)
        }
    }
}

/// Counts down to the start, then down to the end.
struct TimerLabel: View {
    let state: LectureActivityAttributes.ContentState
    var body: some View {
        if Date() < state.start {
            Text(timerInterval: Date()...state.start, countsDown: true)
        } else {
            Text(timerInterval: state.start...state.end, countsDown: true)
        }
    }
}

struct LectureLockScreenView: View {
    let attributes: LectureActivityAttributes
    let state: LectureActivityAttributes.ContentState

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(attributes.courseCode).font(.caption.bold()).padding(.horizontal, 8).padding(.vertical, 3)
                    .background(.white.opacity(0.18), in: Capsule())
                Spacer()
                Text(Date() < state.start ? "تبدأ بعد" : "تنتهي بعد").font(.caption).opacity(0.8)
                TimerLabel(state: state).font(.headline.monospacedDigit()).frame(maxWidth: 70)
            }
            Text(attributes.courseTitle).font(.headline).lineLimit(1)
            ProgressView(timerInterval: state.start...state.end, countsDown: false) { EmptyView() } currentValueLabel: { EmptyView() }
                .tint(UnioColor.accent)
            HStack {
                Label(state.isOnline ? "أونلاين" : (state.room ?? "—"), systemImage: state.isOnline ? "video.fill" : "mappin.and.ellipse")
                    .font(.caption)
                Spacer()
                Text("\(state.start.formatted(date: .omitted, time: .shortened)) – \(state.end.formatted(date: .omitted, time: .shortened))")
                    .font(.caption.monospacedDigit())
            }
        }
        .foregroundStyle(.white)
        .padding()
    }
}
