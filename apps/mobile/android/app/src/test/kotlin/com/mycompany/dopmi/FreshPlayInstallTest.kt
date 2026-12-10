package com.mycompany.dopmi

import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class FreshPlayInstallTest {
    private val playStore = "com.android.vending"
    private val installed = 1750000000000L
    private val hour = 3600000L

    @Test
    fun admitsAnOriginalPlayInstallUpToTheFirstHour() {
        assertTrue(isFreshPlayInstall(playStore, installed, installed, installed))
        assertTrue(isFreshPlayInstall(playStore, installed, installed, installed + hour - 1))
        assertFalse(isFreshPlayInstall(playStore, installed, installed, installed + hour))
    }

    @Test
    fun rejectsUnknownOrNonPlayInstallers() {
        assertFalse(isFreshPlayInstall(null, installed, installed, installed))
        assertFalse(isFreshPlayInstall("com.android.shell", installed, installed, installed))
    }

    @Test
    fun rejectsUpdatesAndMissingOrFutureInstallTimes() {
        assertFalse(isFreshPlayInstall(playStore, installed, installed + 1, installed + 2))
        assertFalse(isFreshPlayInstall(playStore, 0, 0, 0))
        assertFalse(isFreshPlayInstall(playStore, installed, installed, installed - 1))
    }
}
