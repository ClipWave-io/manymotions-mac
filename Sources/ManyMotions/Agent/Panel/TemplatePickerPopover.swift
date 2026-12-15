import SwiftUI

/// The chat's "/" menu: templates matching what follows the slash.
struct TemplatePickerPopover: View {
    let candidates: [TemplateEntry]
    @Binding var highlightedIndex: Int
    let onPick: (TemplateEntry) -> Void

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    if candidates.isEmpty {
                        Text(L10n.string("No templates match."))
                            .font(.system(size: AppTheme.FontSize.sm))
                            .foregroundStyle(AppTheme.Text.tertiaryColor)
                            .padding(AppTheme.Spacing.md)
                    }
                    ForEach(Array(candidates.enumerated()), id: \.element.id) { index, entry in
                        Button { onPick(entry) } label: {
                            HStack(spacing: AppTheme.Spacing.smMd) {
                                TemplatePoster(entry: entry, compact: true)
                                    .frame(width: 28, height: 28)
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(verbatim: entry.title)
                                        .font(.system(size: AppTheme.FontSize.sm, weight: AppTheme.FontWeight.medium))
                                        .foregroundStyle(AppTheme.Text.primaryColor)
                                        .lineLimit(1)
                                    Text(verbatim: entry.category)
                                        .font(.system(size: AppTheme.FontSize.xs))
                                        .foregroundStyle(AppTheme.Text.tertiaryColor)
                                }
                                Spacer(minLength: 0)
                            }
                            .padding(.horizontal, AppTheme.Spacing.smMd)
                            .padding(.vertical, AppTheme.Spacing.xs)
                            .background(
                                RoundedRectangle(cornerRadius: AppTheme.Radius.sm)
                                    .fill(index == highlightedIndex ? AppTheme.Accent.primary.opacity(0.18) : .clear)
                            )
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .id(entry.id)
                    }
                }
                .padding(AppTheme.Spacing.xs)
            }
            .onChange(of: highlightedIndex) { _, index in
                if candidates.indices.contains(index) { proxy.scrollTo(candidates[index].id) }
            }
        }
        .frame(width: 300, height: 320)
        .glassEffect(.clear, in: .rect(cornerRadius: AppTheme.Radius.md))
    }
}
