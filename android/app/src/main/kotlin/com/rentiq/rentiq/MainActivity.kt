package com.rentiq.rentiq

import android.Manifest
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.provider.Settings
import android.location.Address
import android.location.Geocoder
import android.location.Location
import android.location.LocationListener
import android.location.LocationManager
import android.os.Build
import android.os.Bundle
import android.os.CancellationSignal
import android.os.Handler
import android.os.Looper
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import androidx.core.content.FileProvider
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.util.Locale
import java.util.concurrent.Executors

class MainActivity : FlutterActivity() {
    private val locationPermissionRequestCode = 9412
    private var pendingLocationResult: MethodChannel.Result? = null
    private val ioExecutor = Executors.newSingleThreadExecutor()
    private val mainHandler = Handler(Looper.getMainLooper())

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "com.rentiq.rentiq/device",
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "getPrimaryAbi" -> {
                    result.success(Build.SUPPORTED_ABIS.firstOrNull() ?: "")
                }
                "getCurrentLocation" -> {
                    handleGetCurrentLocation(result)
                }
                "openAppSettings" -> {
                    val intent = Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS).apply {
                        data = Uri.fromParts("package", packageName, null)
                        addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                    }
                    runCatching { startActivity(intent) }
                    result.success(true)
                }
                "openLocationSettings" -> {
                    val intent = Intent(Settings.ACTION_LOCATION_SOURCE_SETTINGS).apply {
                        addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                    }
                    runCatching { startActivity(intent) }
                    result.success(true)
                }
                "installApk" -> {
                    val path = call.argument<String>("path").orEmpty().trim()
                    handleInstallApk(path, result)
                }
                else -> result.notImplemented()
            }
        }
    }

    private fun hasLocationPermission(): Boolean {
        val fine = ContextCompat.checkSelfPermission(
            this,
            Manifest.permission.ACCESS_FINE_LOCATION,
        ) == PackageManager.PERMISSION_GRANTED
        val coarse = ContextCompat.checkSelfPermission(
            this,
            Manifest.permission.ACCESS_COARSE_LOCATION,
        ) == PackageManager.PERMISSION_GRANTED
        return fine || coarse
    }

    private fun handleGetCurrentLocation(result: MethodChannel.Result) {
        if (pendingLocationResult != null) {
            result.error("BUSY", "Location request already in progress.", null)
            return
        }
        if (!hasLocationPermission()) {
            pendingLocationResult = result
            ActivityCompat.requestPermissions(
                this,
                arrayOf(
                    Manifest.permission.ACCESS_FINE_LOCATION,
                    Manifest.permission.ACCESS_COARSE_LOCATION,
                ),
                locationPermissionRequestCode,
            )
            return
        }
        fetchLocation(result)
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray,
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode != locationPermissionRequestCode) return
        val pending = pendingLocationResult ?: return
        pendingLocationResult = null
        val granted = grantResults.any { it == PackageManager.PERMISSION_GRANTED }
        if (!granted) {
            val permanentlyDenied = permissions.any {
                !ActivityCompat.shouldShowRequestPermissionRationale(this, it)
            }
            pending.error(
                if (permanentlyDenied) "PERMISSION_DENIED_FOREVER" else "PERMISSION_DENIED",
                "Location permission is required to detect your current city.",
                null,
            )
            return
        }
        fetchLocation(pending)
    }

    @Suppress("MissingPermission")
    private fun fetchLocation(result: MethodChannel.Result) {
        val lm = getSystemService(Context.LOCATION_SERVICE) as? LocationManager
        if (lm == null) {
            result.error("UNAVAILABLE", "Location service is unavailable on this device.", null)
            return
        }
        val gpsEnabled = runCatching { lm.isProviderEnabled(LocationManager.GPS_PROVIDER) }.getOrDefault(false)
        val netEnabled = runCatching { lm.isProviderEnabled(LocationManager.NETWORK_PROVIDER) }.getOrDefault(false)
        if (!gpsEnabled && !netEnabled) {
            result.error("LOCATION_DISABLED", "Please turn on GPS / Location services and try again.", null)
            return
        }

        // Fast path: use a recent cached fix (< 3 minutes) if available.
        val providers = buildList {
            if (netEnabled) add(LocationManager.NETWORK_PROVIDER)
            if (gpsEnabled) add(LocationManager.GPS_PROVIDER)
        }
        val nowMs = System.currentTimeMillis()
        var bestRecent: Location? = null
        for (p in providers) {
            val loc = runCatching { lm.getLastKnownLocation(p) }.getOrNull() ?: continue
            if (nowMs - loc.time < 3 * 60 * 1000L) {
                if (bestRecent == null || loc.accuracy < bestRecent.accuracy) {
                    bestRecent = loc
                }
            }
        }
        if (bestRecent != null) {
            resolveLocationWithGeocode(bestRecent, result)
            return
        }

        val targetProvider = if (netEnabled) LocationManager.NETWORK_PROVIDER else LocationManager.GPS_PROVIDER
        var finished = false
        var activeSignal: CancellationSignal? = null
        var activeListener: LocationListener? = null
        val timeoutRunnable = Runnable {
            if (!finished) {
                finished = true
                activeSignal?.cancel()
                activeListener?.let { runCatching { lm.removeUpdates(it) } }
                // Fall back to any older last-known fix if GPS timed out indoors.
                val fallback = providers.mapNotNull { runCatching { lm.getLastKnownLocation(it) }.getOrNull() }
                    .maxByOrNull { it.time }
                if (fallback != null) {
                    resolveLocationWithGeocode(fallback, result)
                } else {
                    result.error("TIMEOUT", "Could not detect your location. Try again or pick a city manually.", null)
                }
            }
        }
        mainHandler.postDelayed(timeoutRunnable, 12_000L)

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            val signal = CancellationSignal()
            activeSignal = signal
            runCatching {
                lm.getCurrentLocation(
                    targetProvider,
                    signal,
                    ContextCompat.getMainExecutor(this),
                ) { location ->
                    if (finished) return@getCurrentLocation
                    finished = true
                    mainHandler.removeCallbacks(timeoutRunnable)
                    if (location != null) {
                        resolveLocationWithGeocode(location, result)
                    } else {
                        val fallback = providers.mapNotNull { runCatching { lm.getLastKnownLocation(it) }.getOrNull() }
                            .maxByOrNull { it.time }
                        if (fallback != null) {
                            resolveLocationWithGeocode(fallback, result)
                        } else {
                            result.error("NO_FIX", "Unable to determine current location.", null)
                        }
                    }
                }
            }.onFailure {
                if (!finished) {
                    finished = true
                    mainHandler.removeCallbacks(timeoutRunnable)
                    result.error("LOCATION_ERROR", it.message ?: "Unable to fetch location.", null)
                }
            }
        } else {
            val listener = object : LocationListener {
                override fun onLocationChanged(location: Location) {
                    if (finished) return
                    finished = true
                    mainHandler.removeCallbacks(timeoutRunnable)
                    lm.removeUpdates(this)
                    resolveLocationWithGeocode(location, result)
                }
                override fun onProviderEnabled(provider: String) {}
                override fun onProviderDisabled(provider: String) {}
                @Deprecated("Deprecated in Java")
                override fun onStatusChanged(provider: String?, status: Int, extras: Bundle?) {}
            }
            activeListener = listener
            runCatching {
                @Suppress("DEPRECATION")
                lm.requestSingleUpdate(targetProvider, listener, Looper.getMainLooper())
            }.onFailure {
                if (!finished) {
                    finished = true
                    mainHandler.removeCallbacks(timeoutRunnable)
                    result.error("LOCATION_ERROR", it.message ?: "Unable to fetch location.", null)
                }
            }
        }
    }

    private fun resolveLocationWithGeocode(location: Location, result: MethodChannel.Result) {
        ioExecutor.execute {
            var city = ""
            var locality = ""
            var state = ""
            var displayAddress = ""
            if (Geocoder.isPresent()) {
                runCatching {
                    val geocoder = Geocoder(this, Locale.getDefault())
                    @Suppress("DEPRECATION")
                    val addresses: List<Address>? = geocoder.getFromLocation(location.latitude, location.longitude, 1)
                    val addr = addresses?.firstOrNull()
                    if (addr != null) {
                        city = (addr.locality ?: addr.subAdminArea ?: addr.adminArea ?: "").trim()
                        locality = (addr.subLocality ?: addr.thoroughfare ?: addr.featureName ?: "").trim()
                        state = (addr.adminArea ?: "").trim()
                        displayAddress = listOf(locality, city, addr.countryName ?: "")
                            .filter { it.isNotBlank() }
                            .distinct()
                            .joinToString(", ")
                    }
                }
            }
            mainHandler.post {
                result.success(
                    mapOf(
                        "latitude" to location.latitude,
                        "longitude" to location.longitude,
                        "city" to city,
                        "locality" to locality,
                        "state" to state,
                        "displayAddress" to displayAddress,
                    ),
                )
            }
        }
    }

    private fun handleInstallApk(path: String, result: MethodChannel.Result) {
        if (path.isBlank()) {
            result.error("INVALID_PATH", "APK path is empty.", null)
            return
        }
        val file = File(path)
        if (!file.exists()) {
            result.error("NOT_FOUND", "Downloaded APK file was not found.", null)
            return
        }
        if (file.length() < 1_000_000L) {
            runCatching { file.delete() }
            result.error(
                "INVALID_APK",
                "Downloaded update file is incomplete. Please tap Retry or Open in Browser.",
                null,
            )
            return
        }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O &&
            !packageManager.canRequestPackageInstalls()
        ) {
            val settingsIntent = Intent(Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES).apply {
                data = Uri.fromParts("package", packageName, null)
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            }
            runCatching { startActivity(settingsIntent) }
            result.success("NEEDS_PERMISSION")
            return
        }
        ioExecutor.execute {
            val archiveInfo = runCatching {
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                    packageManager.getPackageArchiveInfo(
                        file.absolutePath,
                        PackageManager.PackageInfoFlags.of(0),
                    )
                } else {
                    @Suppress("DEPRECATION")
                    packageManager.getPackageArchiveInfo(file.absolutePath, 0)
                }
            }.getOrNull()

            mainHandler.post {
                if (archiveInfo == null || archiveInfo.packageName != packageName) {
                    runCatching { file.delete() }
                    result.error(
                        "INVALID_APK",
                        "Downloaded update file is corrupted or incompatible with this device. Please tap Retry or Open in Browser.",
                        null,
                    )
                    return@post
                }
                runCatching {
                    val uri = FileProvider.getUriForFile(this, "$packageName.fileprovider", file)
                    val intent = Intent(Intent.ACTION_VIEW).apply {
                        setDataAndType(uri, "application/vnd.android.package-archive")
                        addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_GRANT_READ_URI_PERMISSION)
                    }
                    startActivity(intent)
                    result.success("LAUNCHED")
                }.onFailure { err ->
                    result.error("INSTALL_ERROR", err.message ?: "Unable to launch APK installer.", null)
                }
            }
        }
    }

    override fun onDestroy() {
        mainHandler.removeCallbacksAndMessages(null)
        pendingLocationResult = null
        ioExecutor.shutdownNow()
        super.onDestroy()
    }
}
