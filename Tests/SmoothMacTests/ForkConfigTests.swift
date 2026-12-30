import Foundation
import Testing
@testable import SmoothMacCore

@Suite("ForkConfig")
struct ForkConfigTests {
    @Test("ForkConfig targets personal fork and disables automatic launch checks")
    func forkDefaults() {
        #expect(ForkConfig.releaseRepo == "cod7ce/bettermac")
        #expect(!ForkConfig.autoCheckUpdatesOnLaunch)
        #expect(ForkConfig.latestReleaseAPIURL == "https://api.github.com/repos/cod7ce/bettermac/releases/latest")
        #expect(ForkConfig.releasesPageURL == "https://github.com/cod7ce/bettermac/releases")

        let json = """
        {
          "tag_name": "v0.0.8",
          "body": "Custom fork release",
          "assets": [
            { "name": "BetterMac-0.0.8-arm64.dmg", "browser_download_url": "https://example.com/arm64.dmg" }
          ]
        }
        """
        let update = AppUpdateHelper.parseLatestReleaseJSON(Data(json.utf8), currentVersion: "0.0.7", arch: "arm64")
        #expect(update?.releaseURL == ForkConfig.releasesPageURL)
    }
}
