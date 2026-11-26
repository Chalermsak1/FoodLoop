import ActivityKit
import SwiftUI
import WidgetKit

struct FoodLoopPickupLiveActivityWidget: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: FoodLoopPickupActivityAttributes.self) { context in
            // Lock Screen & StandBy Live Activity Banner
            FoodLoopLockScreenBannerView(
                attributes: context.attributes,
                state: context.state
            )
            .activityBackgroundTint(FoodLoopLiveActivityPalette.deepForest)
            .activitySystemActionForegroundColor(.white)
            .widgetURL(context.attributes.deepLinkURL)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    FoodLoopDynamicIslandExpandedLeading(
                        attributes: context.attributes,
                        state: context.state
                    )
                }
                DynamicIslandExpandedRegion(.trailing) {
                    FoodLoopDynamicIslandExpandedTrailing(
                        attributes: context.attributes,
                        state: context.state
                    )
                }
                DynamicIslandExpandedRegion(.center) {
                    FoodLoopDynamicIslandExpandedCenter(
                        state: context.state
                    )
                }
                DynamicIslandExpandedRegion(.bottom) {
                    FoodLoopDynamicIslandExpandedBottom(
                        attributes: context.attributes,
                        state: context.state,
                        enableInteractiveLink: true
                    )
                }
            } compactLeading: {
                FoodLoopDynamicIslandCompactLeading(
                    state: context.state
                )
            } compactTrailing: {
                FoodLoopDynamicIslandCompactTrailing(
                    attributes: context.attributes,
                    state: context.state
                )
            } minimal: {
                FoodLoopDynamicIslandMinimalView(
                    state: context.state
                )
            }
            .widgetURL(context.attributes.deepLinkURL)
            .keylineTint(FoodLoopLiveActivityPalette.luminousMint)
        }
    }
}
