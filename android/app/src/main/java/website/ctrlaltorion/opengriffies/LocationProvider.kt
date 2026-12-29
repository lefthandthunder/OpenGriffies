package website.ctrlaltorion.opengriffies

import android.annotation.SuppressLint
import android.content.Context
import android.location.LocationManager
import android.os.Build
import kotlinx.coroutines.suspendCancellableCoroutine
import kotlinx.coroutines.withTimeoutOrNull
import kotlin.coroutines.resume

/** One-shot GPS fix for Live location. */
object LocationProvider {
    @SuppressLint("MissingPermission")
    suspend fun current(context: Context): LatLng? = withTimeoutOrNull(20_000) {
        val lm = context.getSystemService(Context.LOCATION_SERVICE) as? LocationManager ?: return@withTimeoutOrNull null
        try {
            for (provider in listOf(LocationManager.GPS_PROVIDER, LocationManager.NETWORK_PROVIDER)) {
                if (!lm.isProviderEnabled(provider)) continue
                val last = lm.getLastKnownLocation(provider)
                if (last != null && System.currentTimeMillis() - last.time < 5 * 60 * 1000) {
                    return@withTimeoutOrNull LatLng(last.latitude, last.longitude)
                }
            }
            val provider = if (lm.isProviderEnabled(LocationManager.NETWORK_PROVIDER)) {
                LocationManager.NETWORK_PROVIDER
            } else {
                LocationManager.GPS_PROVIDER
            }
            if (Build.VERSION.SDK_INT >= 30) {
                return@withTimeoutOrNull suspendCancellableCoroutine { cont ->
                    try {
                        lm.getCurrentLocation(provider, null, context.mainExecutor) { loc ->
                            if (cont.isActive) cont.resume(loc?.let { LatLng(it.latitude, it.longitude) })
                        }
                    } catch (e: Exception) {
                        if (cont.isActive) cont.resume(null)
                    }
                }
            }
            for (p in listOf(LocationManager.GPS_PROVIDER, LocationManager.NETWORK_PROVIDER)) {
                lm.getLastKnownLocation(p)?.let { return@withTimeoutOrNull LatLng(it.latitude, it.longitude) }
            }
            null
        } catch (e: SecurityException) {
            null
        }
    }
}
