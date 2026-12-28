package com.rentiq.rentiq

import android.Manifest
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.pm.PackageInstaller
import android.content.pm.PackageManager
import android.location.Address
import android.location.Geocoder
import android.location.Location
import android.location.LocationListener
import android.location.LocationManager
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.CancellationSignal
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import androidx.core.content.FileProvider
import androidx.core.content.IntentCompat
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.FileInputStream
import java.util.Locale
import java.util.concurrent.Executors

class MainActivity : FlutterActivity() {
    private val locationPermissionRequestCode = 9412
    private val installStatusAction get() = "$packageName.UPDATE_INSTALL_STATUS"
    private var pendingLocationResult: MethodChannel.Result? = null
    private var deviceChannel: MethodChannel? = null
    private var installReceiverRegistered = false
    private var lastInstallApkPath: String? = null
    private val ioExecutor = Executors.newSingleThreadExecutor()
    private val mainHandler = Handler(Looper.getMainLooper())

    private val installStatusReceiver = object : BroadcastReceiver() {
        override fun onReceive(context: Context?, intent: Intent?) {
            if (intent?.action != installStatusAction) return
            val status = intent.getIntExtra(PackageInstaller.EXTRA_STATUS, -999)
            val statusMessage = intent.getStringExtra(PackageInstaller.EXTRA_STATUS_MESSAGE).orEmpty()
            when (status) {
                PackageInstaller.STATUS_PENDING_USER_ACTION -> {
                    val confirmIntent = IntentCompat.getParcelableExtra(
                        intent,
                        Intent.EXTRA_INTENT,
                        Intent::class.java,
                    )
                    if (confirmIntent != null) {
                        confirmIntent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                        emitInstallStatus(
                            status = "AWAITING_CONFIRMATION",
                            message = "Tap Install on the prompt to finish updating Rentiq.",
                        )
                        runCatching { startActivity(confirmIntent) }.onFailure { err ->
                            emitInstallStatus(
                                status = "FAILED",
                                message = err.message ?: "Unable to show install confirmation.",
                            )
                        }
                    } else {
                        emitInstallStatus(
                            status = "FAILED",
                            message = "System install confirmation intent was missing.",
                        )
                    }
                }
                PackageInstaller.STATUS_SUCCESS -> {
                    lastInstallApkPath?.let { path ->
                        runCatching { File(path).delete() }
                    }
                    lastInstallApkPath = null
                    emitInstallStatus(
                        status = "INSTALLED",
                        message = "Update installed successfully.",
                    )
                }
                PackageInstaller.STATUS_FAILURE_ABORTED -> {
                    emitInstallStatus(
                        status = "CANCELLED",
                        message = "Update installation was cancelled.",
                    )
                }
                PackageInstaller.STATUS_FAILURE_INVALID -> {
                    lastInstallApkPath?.let { path ->
                        runCatching { File(path).delete() }
                    }
                    lastInstallApkPath = null
                    emitInstallStatus(
                        status = "FAILED",
                        message = "The downloaded update file is invalid. Please retry.",
                    )
                }
                PackageInstaller.STATUS_FAILURE_INCOMPATIBLE -> {
                    emitInstallStatus(
                        status = "FAILED",
                        message = "This update is incompatible with your device or installed signature.",
                    )
                }
                PackageInstaller.STATUS_FAILURE_STORAGE -> {
                    emitInstallStatus(
                        status = "FAILED",
                        message = "Not enough storage space to install the update.",
                    )
                }
                else -> {
                    emitInstallStatus(
                        status = "FAILED",
                        message = if (statusMessage.isNotBlank()) statusMessage else "Installation failed (code $status).",
                    )
                }
            }
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        createNotificationChannels()
        registerInstallReceiverIfNeeded()
        val channel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "com.rentiq.rentiq/device",
        )
        deviceChannel = channel
        channel.setMethodCallHandler { call, result ->
            when (call.method) {
                "getPrimaryAbi" -> {
                    result.success(Build.SUPPORTED_ABIS.firstOrNull() ?: "")
                }
                "canInstallPackages" -> {
                    val allowed = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                        packageManager.canRequestPackageInstalls()
                    } else {
                        true
                    }
                    result.success(allowed)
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

    private fun createNotificationChannels() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        val manager = getSystemService(Context.NOTIFICATION_SERVICE) as? NotificationManager ?: return
        val channels = listOf(
            NotificationChannel(
                "rentiq_orders",
                "Orders & Delivery",
                NotificationManager.IMPORTANCE_HIGH,
            ).apply { description = "Booking updates, delivery status, returns, and refunds" },
            NotificationChannel(
                "rentiq_chat",
                "Chat Messages",
                NotificationManager.IMPORTANCE_HIGH,
            ).apply { description = "Messages between renters and providers" },
            NotificationChannel(
                "rentiq_account",
                "Account & Security",
                NotificationManager.IMPORTANCE_DEFAULT,
            ).apply { description = "KYC, support tickets, reviews, and payout updates" },
            NotificationChannel(
                "rentiq_promotions",
                "Offers & Promotions",
                NotificationManager.IMPORTANCE_LOW,
            ).apply { description = "Seasonal offers and featured rental updates" },
        )
        runCatching { manager.createNotificationChannels(channels) }
    }

    private fun registerInstallReceiverIfNeeded() {
        if (installReceiverRegistered) return
        val filter = IntentFilter(installStatusAction)
        runCatching {
            ContextCompat.registerReceiver(
                this,
                installStatusReceiver,
                filter,
                ContextCompat.RECEIVER_NOT_EXPORTED,
            )
            installReceiverRegistered = true
        }
    }

    private fun emitInstallStatus(
        status: String,
        message: String = "",
        progress: Double? = null,
    ) {
        val payload = mutableMapOf<String, Any>(
            "status" to status,
            "message" to message,
        )
        if (progress != null) {
            payload["progress"] = progress
        }
        mainHandler.post {
            deviceChannel?.invokeMethod("onInstallStatus", payload)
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
        lastInstallApkPath = file.absolutePath
        emitInstallStatus(status = "PREPARING", message = "Verifying update package...", progress = 0.05)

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

            if (archiveInfo == null || archiveInfo.packageName != packageName) {
                runCatching { file.delete() }
                mainHandler.post {
                    result.error(
                        "INVALID_APK",
                        "Downloaded update file is corrupted or incompatible with this device. Please tap Retry or Open in Browser.",
                        null,
                    )
                }
                return@execute
            }

            // Stream the verified APK into Android's PackageInstaller session API
            // for true in-app installation progress and clean status callbacks.
            val sessionInstalled = runCatching {
                val installer = packageManager.packageInstaller
                val params = PackageInstaller.SessionParams(
                    PackageInstaller.SessionParams.MODE_FULL_INSTALL,
                ).apply {
                    setAppPackageName(packageName)
                    setSize(file.length())
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                        setRequireUserAction(PackageInstaller.SessionParams.USER_ACTION_NOT_REQUIRED)
                    }
                }
                val sessionId = installer.createSession(params)
                val session = installer.openSession(sessionId)
                try {
                    val totalBytes = file.length().coerceAtLeast(1L)
                    var copied = 0L
                    var lastEmitPercent = -1
                    session.openWrite("rentiq_update", 0, totalBytes).use { out ->
                        FileInputStream(file).use { input ->
                            val buf = ByteArray(64 * 1024)
                            while (true) {
                                val read = input.read(buf)
                                if (read < 0) break
                                out.write(buf, 0, read)
                                copied += read
                                val pct = ((copied * 100L) / totalBytes).toInt()
                                if (pct != lastEmitPercent && (pct % 5 == 0 || pct == 100)) {
                                    lastEmitPercent = pct
                                    emitInstallStatus(
                                        status = "INSTALLING",
                                        message = "Preparing in-app update ($pct%)...",
                                        progress = copied.toDouble() / totalBytes.toDouble(),
                                    )
                                }
                            }
                            session.fsync(out)
                        }
                    }

                    val statusIntent = Intent(installStatusAction).setPackage(packageName)
                    val flags = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                        PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_MUTABLE
                    } else {
                        PendingIntent.FLAG_UPDATE_CURRENT
                    }
                    val pendingIntent = PendingIntent.getBroadcast(
                        this,
                        sessionId,
                        statusIntent,
                        flags,
                    )
                    session.commit(pendingIntent.intentSender)
                } catch (e: Exception) {
                    runCatching { session.abandon() }
                    throw e
                }
                true
            }.getOrDefault(false)

            mainHandler.post {
                if (sessionInstalled) {
                    result.success("SESSION_STARTED")
                } else {
                    // Fallback to FileProvider ACTION_VIEW on OEM ROMs restricting sessions.
                    launchFallbackActionView(file, result)
                }
            }
        }
    }

    private fun launchFallbackActionView(file: File, result: MethodChannel.Result) {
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

    override fun onDestroy() {
        mainHandler.removeCallbacksAndMessages(null)
        pendingLocationResult = null
        if (installReceiverRegistered) {
            runCatching { unregisterReceiver(installStatusReceiver) }
            installReceiverRegistered = false
        }
        ioExecutor.shutdownNow()
        super.onDestroy()
    }
}
