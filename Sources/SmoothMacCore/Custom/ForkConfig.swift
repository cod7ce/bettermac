import Foundation

/// Centralized configuration for the personal `cod7ce/bettermac` fork.
/// Keeping fork overrides inside `Custom/` minimizes rebase conflicts against `upstream/main`.
public enum ForkConfig {
    /// GitHub repository (`owner/repo`) used for manual release checks.
    public static let releaseRepo = "cod7ce/bettermac"

    /// Disable automatic background update checks on launch so upstream releases
    /// never prompt or overwrite a customized self-built app.
    public static let autoCheckUpdatesOnLaunch = false

    public static var latestReleaseAPIURL: String {
        "https://api.github.com/repos/\(releaseRepo)/releases/latest"
    }

    public static var releasesPageURL: String {
        "https://github.com/\(releaseRepo)/releases"
    }
}
