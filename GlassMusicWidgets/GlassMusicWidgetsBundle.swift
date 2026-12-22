import SwiftUI
import WidgetKit
import ActivityKit

@main
struct GlassMusicWidgetsBundle: WidgetBundle {
    var body: some Widget {
        LyricLiveActivityWidget()
    }
}

/// 锁屏 / 灵动岛「桌面歌词」实时活动
struct LyricLiveActivityWidget: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: LyricActivityAttributes.self) { context in
            // 锁屏横幅
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) {
                    Image(systemName: "music.note")
                        .font(.caption2.weight(.bold))
                    Text(context.attributes.songTitle)
                        .font(.caption.weight(.semibold))
                        .lineLimit(1)
                    Spacer(minLength: 6)
                    Text(context.attributes.artist)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Text(Self.lyricLineText(context.state))
                    .font(.headline)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                if !context.state.nextLine.isEmpty {
                    Text(context.state.nextLine)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .activityBackgroundTint(Color.black.opacity(0.55))
            .activitySystemActionForegroundColor(.white)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.center) {
                    VStack(spacing: 3) {
                        Text(Self.lyricLineText(context.state))
                            .font(.headline)
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                        Text("\(context.attributes.songTitle) · \(context.attributes.artist)")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }
            } compactLeading: {
                Image(systemName: "quote.bubble.fill")
            } compactTrailing: {
                Text(context.state.currentLine.isEmpty ? "♪" : context.state.currentLine)
                    .font(.caption2)
                    .lineLimit(1)
                    .frame(maxWidth: 56, alignment: .trailing)
            } minimal: {
                Image(systemName: "quote.bubble.fill")
            }
            .keylineTint(.white)
        }
    }

    private static func lyricLineText(_ state: LyricActivityAttributes.ContentState) -> String {
        if state.currentLine.isEmpty { return state.isPlaying ? "♪ ♫" : "已暂停" }
        return state.currentLine
    }
}
