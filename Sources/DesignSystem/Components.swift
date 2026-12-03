import SwiftUI

// MARK: - Section header

struct SectionHeader: View {
    let title: String
    var showsChevron = false
    var trailing: String?
    var trailingAction: (() -> Void)?

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: DS.Space.s) {
            HStack(alignment: .firstTextBaseline, spacing: DS.Space.xs) {
                Text(title)
                    .font(DS.Typo.sectionTitle)
                    .foregroundStyle(DS.text1)
                    .lineLimit(1)
                if showsChevron {
                    Image(systemName: "chevron.right")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(DS.text3)
                }
            }
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)
            Spacer(minLength: DS.Space.s)
            if let trailing {
                if let trailingAction {
                    Button(trailing, action: trailingAction)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(DS.text1)
                        .frame(minHeight: DS.Size.minTap)
                        .buttonStyle(.plain)
                } else {
                    Text(trailing)
                        .font(.subheadline)
                        .foregroundStyle(DS.text2)
                        .lineLimit(1)
                }
            }
        }
    }
}

// MARK: - Chip

struct Chip: View {
    let title: String
    var systemImage: String?
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                if let systemImage {
                    Image(systemName: systemImage).imageScale(.small)
                }
                Text(title).lineLimit(1)
            }
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(isSelected ? DS.chipOnInk : DS.text1)
            .padding(.horizontal, 14)
            .frame(minHeight: 34)
            .background(isSelected ? DS.chipOn : DS.raised, in: Capsule())
            .overlay(Capsule().strokeBorder(isSelected ? Color.clear : DS.hairline, lineWidth: 0.5))
            .frame(minHeight: DS.Size.minTap)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

// MARK: - Version badge

struct VersionBadgeView: View {
    let badge: VersionBadge

    var body: some View {
        Text(badge.label)
            .font(DS.Typo.badge)
            .foregroundStyle(DS.text2)
            .lineLimit(1)
            .padding(.horizontal, 5)
            .padding(.vertical, 1.5)
            .overlay(
                RoundedRectangle(cornerRadius: 5, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.30), lineWidth: 0.5)
            )
            .fixedSize()
    }
}

// MARK: - Now-playing bars

struct EqualizerBars: View {
    var color: Color = DS.accent
    var height: CGFloat = 14

    var body: some View {
        HStack(alignment: .bottom, spacing: height * 0.14) {
            ForEach(Array([0.55, 1.0, 0.4, 0.75].enumerated()), id: \.offset) { _, fraction in
                RoundedRectangle(cornerRadius: 1)
                    .fill(color)
                    .frame(width: height * 0.16, height: height * fraction)
            }
        }
        .frame(height: height, alignment: .bottom)
        .accessibilityLabel("Now playing")
    }
}

// MARK: - Song row

/// Artwork, title, badges + subtitle, optional trailing accessory. Unavailable items are greyed
/// with their reason underneath.
struct SongRow<Trailing: View>: View {
    let item: VideoItem
    var subtitle: String?
    var isCurrent = false
    var titleLineLimit = 1
    var artSize: CGFloat = DS.Size.rowArt
    var showsBadges = true
    var leadingNumber: Int?
    @ViewBuilder var trailing: () -> Trailing

    private var reason: String? { item.unavailableReason }

    var body: some View {
        HStack(spacing: DS.Space.m) {
            if let leadingNumber {
                Text("\(leadingNumber)")
                    .font(.subheadline.monospacedDigit())
                    .foregroundStyle(DS.text3)
                    .frame(minWidth: 18, alignment: .trailing)
            }
            ArtworkView(source: ArtworkSource(item))
                .frame(width: artSize, height: artSize)
                .overlay {
                    if isCurrent {
                        RoundedRectangle(cornerRadius: DS.Radius.thumb, style: .continuous)
                            .fill(Color.black.opacity(0.45))
                        EqualizerBars(height: artSize * 0.32)
                    }
                }
                .grayscale(reason == nil ? 0 : 1)
                .opacity(reason == nil ? 1 : 0.4)

            VStack(alignment: .leading, spacing: 3) {
                Text(item.title)
                    .font(DS.Typo.rowTitle)
                    .foregroundStyle(isCurrent ? DS.accent : (reason == nil ? DS.text1 : DS.text3))
                    .lineLimit(titleLineLimit)
                HStack(spacing: 6) {
                    if showsBadges {
                        ForEach(item.versionBadges.prefix(2), id: \.self) { badge in
                            VersionBadgeView(badge: badge)
                        }
                    }
                    Text(subtitle ?? defaultSubtitle)
                        .font(DS.Typo.rowSubtitle)
                        .foregroundStyle(reason == nil ? DS.text2 : DS.text3)
                        .lineLimit(1)
                }
                if let reason {
                    Label(reason, systemImage: "nosign")
                        .font(.caption)
                        .foregroundStyle(DS.text3)
                        .lineLimit(2)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            trailing()
        }
        .frame(minHeight: 56)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    private var defaultSubtitle: String {
        var parts = [item.channelTitle]
        if let seconds = item.durationSeconds, seconds > 0 {
            parts.append(ISO8601Duration.clockString(seconds: seconds))
        }
        return parts.filter { !$0.isEmpty }.joined(separator: " · ")
    }
}

extension SongRow where Trailing == EmptyView {
    init(
        item: VideoItem,
        subtitle: String? = nil,
        isCurrent: Bool = false,
        titleLineLimit: Int = 1,
        artSize: CGFloat = DS.Size.rowArt,
        showsBadges: Bool = true,
        leadingNumber: Int? = nil
    ) {
        self.init(
            item: item,
            subtitle: subtitle,
            isCurrent: isCurrent,
            titleLineLimit: titleLineLimit,
            artSize: artSize,
            showsBadges: showsBadges,
            leadingNumber: leadingNumber,
            trailing: { EmptyView() }
        )
    }
}

/// The "•••" button on rows: 44 pt target, quiet glyph.
struct MoreGlyph: View {
    var body: some View {
        Image(systemName: "ellipsis")
            .font(.body.weight(.semibold))
            .foregroundStyle(DS.text2)
            .frame(width: DS.Size.minTap, height: DS.Size.minTap)
            .contentShape(Rectangle())
    }
}

// MARK: - Segmented pill (Playlists | Songs, Song | Video, list | grid)

struct SegmentedPill<Value: Hashable>: View {
    struct Option: Identifiable {
        let value: Value
        let title: String
        var systemImage: String?
        var id: String { title + (systemImage ?? "") }
    }

    let options: [Option]
    @Binding var selection: Value
    var iconOnly = false
    var glass = false

    var body: some View {
        HStack(spacing: 2) {
            ForEach(options) { option in
                let selected = option.value == selection
                Button {
                    withAnimation(.snappy(duration: 0.25)) { selection = option.value }
                } label: {
                    HStack(spacing: 6) {
                        if let systemImage = option.systemImage {
                            Image(systemName: systemImage)
                        }
                        if !iconOnly {
                            Text(option.title).lineLimit(1)
                        }
                    }
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(selected ? DS.text1 : DS.text2)
                    .padding(.horizontal, iconOnly ? 12 : 16)
                    .frame(maxWidth: iconOnly ? nil : .infinity, minHeight: 36)
                    .background {
                        if selected {
                            Capsule().fill(Color.white.opacity(0.12))
                        }
                    }
                    .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(option.title)
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
        .padding(3)
        .frame(minHeight: DS.Size.minTap)
        .background {
            if glass {
                Capsule().fill(Color.clear).dsGlass(Capsule())
            } else {
                Capsule().fill(DS.raised).overlay(Capsule().strokeBorder(DS.hairline, lineWidth: 0.5))
            }
        }
    }
}

// MARK: - Progress ring (mini-player artwork)

struct ProgressRing: View {
    let progress: Double
    var lineWidth: CGFloat = 2.5

    var body: some View {
        ZStack {
            Circle().stroke(Color.black.opacity(0.45), lineWidth: lineWidth)
            Circle()
                .trim(from: 0, to: max(0.001, min(progress, 1)))
                .stroke(DS.accent, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
        }
        .accessibilityHidden(true)
    }
}

// MARK: - Empty state

struct EmptyStateView<Actions: View>: View {
    let systemImage: String
    let title: String
    let message: String
    @ViewBuilder var actions: () -> Actions

    var body: some View {
        VStack(spacing: DS.Space.l) {
            ZStack {
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .stroke(DS.text3, lineWidth: 1.5)
                    .frame(width: 64, height: 64)
                    .rotationEffect(.degrees(-8))
                    .offset(x: -26)
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .stroke(DS.text3, style: StrokeStyle(lineWidth: 1.5, dash: [4, 4]))
                    .frame(width: 64, height: 64)
                    .rotationEffect(.degrees(8))
                    .offset(x: 26)
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(DS.raised2)
                    .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(DS.text3, lineWidth: 1.5))
                    .frame(width: 70, height: 70)
                    .overlay(Image(systemName: systemImage).font(.title2).foregroundStyle(DS.text2))
            }
            .frame(height: 96)
            .accessibilityHidden(true)

            VStack(spacing: DS.Space.s) {
                Text(title)
                    .font(DS.Typo.sectionTitle.width(.expanded))
                    .foregroundStyle(DS.text1)
                    .multilineTextAlignment(.center)
                Text(message)
                    .font(.body)
                    .foregroundStyle(DS.text2)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            actions()
        }
        .padding(.horizontal, DS.gutter)
        .frame(maxWidth: .infinity)
    }
}

/// A raised card row used by empty states: icon well, title, subtitle, chevron.
struct ActionCard: View {
    let systemImage: String
    let title: String
    let subtitle: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: DS.Space.m) {
                Image(systemName: systemImage)
                    .font(.title3)
                    .foregroundStyle(DS.text1)
                    .frame(width: 44, height: 44)
                    .background(DS.raised2, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(DS.Typo.rowTitle).foregroundStyle(DS.text1)
                    Text(subtitle).font(.subheadline).foregroundStyle(DS.text2)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: "chevron.right")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(DS.text3)
            }
            .padding(DS.Space.m)
            .dsCard()
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Toast

struct ToastView: View {
    let toast: ToastMessage
    let dismiss: () -> Void

    var body: some View {
        HStack(spacing: DS.Space.s) {
            Image(systemName: toast.systemImage)
                .font(.footnote.weight(.bold))
                .frame(width: 24, height: 24)
                .background(Color.white.opacity(0.14), in: Circle())
            Text(toast.text)
                .font(.subheadline.weight(.semibold))
                .lineLimit(2)
                .frame(maxWidth: .infinity, alignment: .leading)
            if let undo = toast.undo {
                Button {
                    undo()
                    dismiss()
                } label: {
                    Text("Undo")
                        .font(.subheadline.weight(.bold))
                        .padding(.horizontal, 14)
                        .frame(minHeight: 34)
                        .background(Color.white.opacity(0.12), in: Capsule())
                        .frame(minHeight: DS.Size.minTap)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .foregroundStyle(DS.text1)
        .padding(.leading, 12)
        .padding(.trailing, toast.undo == nil ? 16 : 6)
        .frame(minHeight: 48)
        .dsGlass(Capsule())
        .padding(.horizontal, DS.gutter * 2)
        .accessibilityElement(children: .contain)
    }
}
