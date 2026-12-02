import SwiftUI

/// 面板根视图：一块玻璃，里面按展开状态换内容。
struct IslandRootView: View {
    @ObservedObject var model: IslandModel

    private var radius: CGFloat {
        model.expanded ? IslandSize.expandedRadius : IslandSize.collapsedRadius
    }

    var body: some View {
        Group {
            if model.expanded {
                ExpandedView(model: model)
                    .transition(.opacity)
            } else {
                CollapsedView(model: model)
                    .transition(.opacity)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(GlassSurface(radius: radius))
        .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
        .animation(.easeOut(duration: 0.18), value: model.expanded)
    }
}
