package com.jackabee.mealie

import android.content.pm.PackageManager
import com.jackabee.mealie.data.settings.AppIconManager
import com.jackabee.mealie.data.settings.AppIconOption
import com.jackabee.mealie.data.settings.AppSettings
import com.jackabee.mealie.data.settings.LauncherComponentController
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class AppIconSettingsTest {

    private class FakeLauncherController(
        private val failOnSet: Boolean = false,
    ) : LauncherComponentController {
        val states = mutableMapOf<String, Int>()
        val calls = mutableListOf<Pair<String, Boolean>>()

        override fun getComponentEnabledSetting(className: String): Int =
            states[className] ?: PackageManager.COMPONENT_ENABLED_STATE_DEFAULT

        override fun setComponentEnabled(className: String, enabled: Boolean) {
            if (failOnSet) throw SecurityException("denied")
            calls.add(className to enabled)
            states[className] = if (enabled) {
                PackageManager.COMPONENT_ENABLED_STATE_ENABLED
            } else {
                PackageManager.COMPONENT_ENABLED_STATE_DISABLED
            }
        }
    }

    @Test
    fun appSettingsDefaultsToFlameAndPersistsCustomSelection() {
        val kv = FakeKeyValueStore()
        val settings = AppSettings(kv)
        assertEquals(AppIconOption.FLAME, settings.appIcon)

        settings.appIcon = AppIconOption.SAGE
        assertEquals(AppIconOption.SAGE, settings.appIcon)

        kv.putString("mealie_app_icon", "unknown-value")
        assertEquals(AppIconOption.FLAME, settings.appIcon)
    }

    @Test
    fun allIconOptionsHaveUniqueRawAndAliasNames() {
        val entries = AppIconOption.entries
        assertEquals(6, entries.size)
        assertEquals(entries.size, entries.map { it.raw }.toSet().size)
        assertEquals(entries.size, entries.map { it.aliasClassName }.toSet().size)
        for (option in entries) {
            assertEquals(option, AppIconOption.fromRaw(option.raw))
        }
    }

    @Test
    fun applyEnablesSelectedAliasFirstThenDisablesOthers() {
        val controller = FakeLauncherController()
        val ok = AppIconManager.apply(controller, AppIconOption.CERISE)

        assertTrue(ok)
        assertEquals(AppIconOption.entries.size, controller.calls.size)
        // Selected alias must be enabled first so launcher never sees 0 enabled icons.
        assertEquals(AppIconOption.CERISE.aliasClassName to true, controller.calls.first())
        for (option in AppIconOption.entries) {
            val expectedState = if (option == AppIconOption.CERISE) {
                PackageManager.COMPONENT_ENABLED_STATE_ENABLED
            } else {
                PackageManager.COMPONENT_ENABLED_STATE_DISABLED
            }
            assertEquals(expectedState, controller.states[option.aliasClassName])
        }
        assertEquals(AppIconOption.CERISE, AppIconManager.currentIcon(controller, AppIconOption.FLAME))
    }

    @Test
    fun applyReturnsFalseWhenPackageManagerThrows() {
        val controller = FakeLauncherController(failOnSet = true)
        val ok = AppIconManager.apply(controller, AppIconOption.OBSIDIAN)
        assertFalse(ok)
        assertEquals(AppIconOption.FLAME, AppIconManager.currentIcon(controller, AppIconOption.FLAME))
    }
}
