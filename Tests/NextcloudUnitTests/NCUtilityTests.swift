// SPDX-FileCopyrightText: Nextcloud GmbH
// SPDX-FileCopyrightText: 2026 GitHub Copilot
// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation
import Testing
@testable import Nextcloud

@Suite("Utility formatting")
struct NCUtilityTests {
    @Test("Badge counts use the selected locale for compact formatting")
    func badgeCountsUseSelectedLocale() {
        let utility = NCUtility()
        let germanCount = utility.formatBadgeCount(28_499, locale: Locale(identifier: "de_DE"))
        let englishCount = utility.formatBadgeCount(28_423, locale: Locale(identifier: "en_US"))

        #expect(germanCount == "28 Tsd.")
        #expect(!germanCount.contains("K"))
        #expect(englishCount == "28K")
    }

    @Test("Badge counts at or below 9,999 remain unabridged")
    func smallBadgeCountsRemainUnabridged() {
        #expect(NCUtility().formatBadgeCount(9_999, locale: Locale(identifier: "de_DE")) == "9999")
    }
}
