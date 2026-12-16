import SwiftUI

/// What the home window's main area shows.
enum HomeDestination: Hashable {
    case home
    case allProjects
    case templates(String?)
    case recentTemplates
    case agentTemplates
    case myTemplates
}

struct HomeView: View {
    @Bindable private var onboarding = OnboardingStore.shared
    @Bindable private var changelog = ChangelogStore.shared
    @State private var destination: HomeDestination = .home

    var body: some View {
        HStack(spacing: 0) {
            HomeSidebar(destination: $destination)
                .frame(width: AppTheme.Settings.sidebarWidth)

            content
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(AppTheme.Background.baseColor.opacity(AppTheme.Opacity.medium))
        }
        .frame(
            minWidth: AppTheme.Window.homeMin.width,
            maxWidth: .infinity,
            minHeight: AppTheme.Window.homeMin.height,
            maxHeight: .infinity
        )
        .background(.ultraThinMaterial)
        .focusEffectDisabled()
        .task { await VisualModelLoader.shared.prepare() }
        .onAppear { changelog.checkForWhatsNew() }
        .overlay {
            ZStack {
                if !onboarding.isComplete {
                    OnboardingOverlay(onboarding: onboarding)
                } else if let entry = changelog.pending {
                    UpdateOverlay(entry: entry, changelogURL: changelog.changelogURL) {
                        changelog.dismiss()
                    }
                }
            }
            .allowsHitTesting(isModalOverlayPresented)
        }
        .animation(.easeInOut(duration: AppTheme.Anim.transition), value: isModalOverlayPresented)
    }

    private var isModalOverlayPresented: Bool {
        !onboarding.isComplete || changelog.pending != nil
    }

    @ViewBuilder
    private var content: some View {
        switch destination {
        case .home:
            VStack(alignment: .leading, spacing: 0) {
                header
                SampleProjectsStrip()
                HomeTemplatesSection()
                MyProjectsSection()
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        case .allProjects:
            MyProjectsSection()
                .padding(.top, AppTheme.Spacing.lg)
        case .templates(let category):
            MotionTemplatesPage(category: category)
                .id(category ?? "all")
        case .recentTemplates:
            MotionTemplatesPage(category: nil, onlyIds: MotionRecents.ids, title: L10n.string("Recently Used"))
        case .agentTemplates, .myTemplates:
            ScrollView {
                VStack(alignment: .leading, spacing: AppTheme.Spacing.lg) {
                    Text(destination == .myTemplates ? L10n.string("My Templates") : L10n.string("Agent Templates"))
                        .font(.system(size: AppTheme.FontSize.xl))
                    TemplateGallery(initialCategory: destination == .myTemplates ? TemplateLibrary.localCategory : nil) {
                        TemplateLauncher.start($0)
                    }
                }
                .padding(.horizontal, AppTheme.Spacing.xlXxl)
                .padding(.vertical, AppTheme.Spacing.lg)
            }
        }
    }

    private var header: some View {
        HStack(spacing: AppTheme.Spacing.md) {
            WelcomeTitle()

            Spacer()
        }
        .padding(.horizontal, AppTheme.Spacing.xlXxl)
        .padding(.top, AppTheme.Spacing.lg)
        .padding(.bottom, AppTheme.Spacing.xxl)
    }

}

private struct WelcomeTitle: View {
    @Bindable private var account = AccountService.shared

    var body: some View {
        Text(title)
            .font(.system(size: AppTheme.FontSize.title2, weight: .light))
            .tracking(AppTheme.Tracking.tight)
            .foregroundStyle(AppTheme.Text.primaryColor)
    }

    private var title: String {
        if let first = account.account?.user.firstName {
            return L10n.string("Welcome to ManyMotions, \(first)")
        }
        return L10n.string("Welcome to ManyMotions")
    }
}

private struct HomeSidebar: View {
    @Binding var destination: HomeDestination
    @Bindable private var account = AccountService.shared
    @Bindable private var updater = Updater.shared

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if account.isSignedIn {
                IdentityStrip()
            }

            ScrollView {
                VStack(alignment: .leading, spacing: 2) {
                    if !account.isSignedIn && !account.isMisconfigured {
                        SidebarRowButton(
                            label: L10n.string("Sign in"),
                            systemImage: "person.crop.circle",
                            action: { account.signIn() }
                        )
                        if account.isSigningIn {
                            SignInCodeField(account: account)
                        }
                    }
                    row("Home", "house", .home)
                    row("All Projects", "square.grid.2x2", .allProjects)
                    SidebarRowButton(
                        label: L10n.string("Assets"),
                        systemImage: "photo.on.rectangle",
                        action: { SettingsWindowController.shared.show(tab: .assets) }
                    )
                    row("Templates", "sparkles.rectangle.stack", .templates(nil))
                    SidebarRowButton(
                        label: L10n.string("New Project"),
                        systemImage: "plus",
                        action: { AppState.shared.createProjectInteractively() }
                    )
                    SidebarRowButton(
                        label: L10n.string("Open Project"),
                        systemImage: "folder",
                        action: { AppState.shared.openProjectFromPanel() }
                    )

                    sectionTitle("Motion Templates")
                    row("Motion", "chart.line.uptrend.xyaxis", .templates("Motion"))
                    row("Layout", "rectangle.split.2x1", .templates("Layout"))
                    row("Title", "textformat.size", .templates("Title"))
                    row("Transition", "rectangle.righthalf.inset.filled.arrow.right", .templates("Transition"))
                    row("Effects", "sparkles", .templates("Effects"))

                    sectionTitle("Library")
                    row("My Templates", "star.square.on.square", .myTemplates)
                    row("Agent Templates", "wand.and.stars", .agentTemplates)
                    row("Recently Used", "clock", .recentTemplates)
                }
                .padding(.horizontal, AppTheme.Spacing.smMd)
                .padding(.vertical, AppTheme.Spacing.md)
            }

            Spacer(minLength: 0)

            UpdateSidebarCard()
                .padding(.horizontal, AppTheme.Spacing.smMd)
                .padding(.bottom, AppTheme.Spacing.sm)
                .animation(.easeInOut(duration: AppTheme.Anim.transition), value: updater.updateAvailable)

            SidebarRowButton(
                label: L10n.string("Settings"),
                systemImage: "gearshape",
                action: { SettingsWindowController.shared.show() }
            )
            .padding(.horizontal, AppTheme.Spacing.smMd)
            .padding(.bottom, AppTheme.Spacing.md)
        }
        .frame(maxHeight: .infinity, alignment: .top)
    }

    private func row(_ label: String, _ symbol: String, _ target: HomeDestination) -> some View {
        SidebarRowButton(label: label, systemImage: symbol, isSelected: destination == target) { destination = target }
    }

    private func sectionTitle(_ title: String) -> some View {
        Text(L10n.string(key: title))
            .font(.system(size: AppTheme.FontSize.sm, weight: .medium))
            .foregroundStyle(AppTheme.Text.tertiaryColor)
            .padding(.horizontal, AppTheme.Spacing.md)
            .padding(.top, AppTheme.Spacing.lg)
            .padding(.bottom, AppTheme.Spacing.xs)
    }
}

// MARK: - Home window controller

@MainActor
final class HomeWindowController: NSWindowController {
    static let shared = HomeWindowController()

    private init() {
        let hostingController = NSHostingController(rootView: HomeView().appLocalization().tint(AppTheme.Accent.primary))
        hostingController.sizingOptions = .minSize
        let window = NSWindow(contentViewController: hostingController)
        window.setContentSize(AppTheme.Window.homeDefault)
        window.minSize = AppTheme.Window.homeMin
        window.title = AppIdentity.name
        window.backgroundColor = AppTheme.Background.base.withAlphaComponent(0.4)
        window.isOpaque = false
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.isMovableByWindowBackground = true
        window.styleMask.insert(.fullSizeContentView)
        window.collectionBehavior = [.fullScreenNone]
        window.center()

        super.init(window: window)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }
}
