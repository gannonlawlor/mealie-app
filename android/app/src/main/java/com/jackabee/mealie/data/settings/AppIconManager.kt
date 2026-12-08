package com.jackabee.mealie.data.settings

import android.content.ComponentName
import android.content.Context
import android.content.pm.PackageManager
import androidx.annotation.DrawableRes
import com.jackabee.mealie.R
import com.jackabee.mealie.ui.viewmodel.AppLog

@DrawableRes
fun AppIconOption.previewDrawableRes(): Int = when (this) {
    AppIconOption.FLAME -> R.drawable.icon_preview_flame
    AppIconOption.SAGE -> R.drawable.icon_preview_sage
    AppIconOption.CERISE -> R.drawable.icon_preview_cerise
    AppIconOption.COBALT -> R.drawable.icon_preview_cobalt
    AppIconOption.PORCELAIN -> R.drawable.icon_preview_porcelain
    AppIconOption.OBSIDIAN -> R.drawable.icon_preview_obsidian
}

/** Abstraction over [PackageManager] component toggling so switching logic can be unit tested on JVM. */
interface LauncherComponentController {
    fun getComponentEnabledSetting(className: String): Int
    fun setComponentEnabled(className: String, enabled: Boolean)
}

private class AndroidLauncherComponentController(private val context: Context) : LauncherComponentController {
    private val pm: PackageManager = context.packageManager
    private val packageName: String = context.packageName

    override fun getComponentEnabledSetting(className: String): Int =
        pm.getComponentEnabledSetting(ComponentName(packageName, className))

    override fun setComponentEnabled(className: String, enabled: Boolean) {
        val state = if (enabled) {
            PackageManager.COMPONENT_ENABLED_STATE_ENABLED
        } else {
            PackageManager.COMPONENT_ENABLED_STATE_DISABLED
        }
        pm.setComponentEnabledSetting(
            ComponentName(packageName, className),
            state,
            PackageManager.DONT_KILL_APP,
        )
    }
}

/**
 * Switches Android launcher icons by enabling the selected `<activity-alias>`
 * in `AndroidManifest.xml` and disabling the others.
 */
object AppIconManager {
    private const val TAG = "AppIconManager"

    fun currentIcon(context: Context, fallback: AppIconOption): AppIconOption =
        currentIcon(AndroidLauncherComponentController(context.applicationContext), fallback)

    internal fun currentIcon(
        controller: LauncherComponentController,
        fallback: AppIconOption,
    ): AppIconOption {
        return try {
            AppIconOption.entries.firstOrNull { option ->
                controller.getComponentEnabledSetting(option.aliasClassName) ==
                    PackageManager.COMPONENT_ENABLED_STATE_ENABLED
            } ?: fallback
        } catch (t: Throwable) {
            AppLog.w(TAG, "Failed to read current launcher icon alias", t)
            fallback
        }
    }

    /**
     * Enables [selected] first so the launcher always sees at least one active entry,
     * then disables every other alias. Returns `true` on success.
     */
    fun apply(context: Context, selected: AppIconOption): Boolean =
        apply(AndroidLauncherComponentController(context.applicationContext), selected)

    internal fun apply(
        controller: LauncherComponentController,
        selected: AppIconOption,
    ): Boolean {
        return try {
            controller.setComponentEnabled(selected.aliasClassName, enabled = true)
            for (option in AppIconOption.entries) {
                if (option != selected) {
                    controller.setComponentEnabled(option.aliasClassName, enabled = false)
                }
            }
            true
        } catch (t: Throwable) {
            AppLog.w(TAG, "Failed to switch launcher icon to ${selected.raw}", t)
            false
        }
    }
}
