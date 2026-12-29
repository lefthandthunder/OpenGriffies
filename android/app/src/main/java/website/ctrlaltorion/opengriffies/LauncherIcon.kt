package website.ctrlaltorion.opengriffies

import android.content.ComponentName
import android.content.Context
import android.content.pm.PackageManager
import android.os.Build

/** Only the launcher aliases change. Widgets and notifications still open MainActivity directly. */
internal object LauncherIcon {
    private const val originalClass = "website.ctrlaltorion.opengriffies.OriginalLauncher"
    private const val neutralClass = "website.ctrlaltorion.opengriffies.NeutralLauncher"

    fun isNeutral(context: Context): Boolean = context.packageManager.getComponentEnabledSetting(
        ComponentName(context.packageName, neutralClass),
    ) == PackageManager.COMPONENT_ENABLED_STATE_ENABLED

    fun setNeutral(context: Context, neutral: Boolean): Boolean {
        val manager = context.packageManager
        // The package differs between the Standard and F-Droid variants; the class names don't.
        val show = ComponentName(context.packageName, if (neutral) neutralClass else originalClass)
        val hide = ComponentName(context.packageName, if (neutral) originalClass else neutralClass)
        val enabled = PackageManager.COMPONENT_ENABLED_STATE_ENABLED
        val disabled = PackageManager.COMPONENT_ENABLED_STATE_DISABLED
        val flags = PackageManager.DONT_KILL_APP
        return runCatching {
            if (Build.VERSION.SDK_INT >= 33) {
                manager.setComponentEnabledSettings(listOf(
                    PackageManager.ComponentEnabledSetting(show, enabled, flags),
                    PackageManager.ComponentEnabledSetting(hide, disabled, flags),
                ))
            } else {
                val previousState = manager.getComponentEnabledSetting(show)
                // Enable the replacement before disabling the old entry; one always remains open.
                manager.setComponentEnabledSetting(show, enabled, flags)
                try {
                    manager.setComponentEnabledSetting(hide, disabled, flags)
                } catch (error: RuntimeException) {
                    manager.setComponentEnabledSetting(show, previousState, flags)
                    throw error
                }
            }
        }.isSuccess
    }
}
