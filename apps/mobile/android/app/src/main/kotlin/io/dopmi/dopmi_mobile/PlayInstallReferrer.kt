package com.mycompany.dopmi

import android.content.Context
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.util.Log
import com.android.installreferrer.api.InstallReferrerClient
import com.android.installreferrer.api.InstallReferrerStateListener
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

internal fun registerPlayInstallReferrer(engine: FlutterEngine, context: Context) {
    MethodChannel(
        engine.dartExecutor.binaryMessenger,
        "io.dopmi.app/play_install_referrer",
    ).setMethodCallHandler { call, result ->
        when (call.method) {
            "read" -> readPlayInstallReferrer(
                context,
                result,
                call.argument<Boolean>("diagnostics") == true,
            )
            "readFresh" -> {
                val fresh = try {
                    isFreshPlayInstall(context)
                } catch (_: Exception) {
                    result.error("play_referrer_unavailable", null, null)
                    return@setMethodCallHandler
                }
                if (fresh) {
                    readPlayInstallReferrer(context, result, diagnostics = false)
                } else {
                    result.success(null)
                }
            }
            else -> result.notImplemented()
        }
    }
}

@Suppress("DEPRECATION")
private fun isFreshPlayInstall(context: Context): Boolean {
    val packages = context.packageManager
    val name = context.packageName
    val installer = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
        val source = packages.getInstallSourceInfo(name)
        // ADB can name an installer of record. Exclude a known shell install,
        // while allowing Play to use a system delegate on a certified device.
        if (source.initiatingPackageName == "com.android.shell") return false
        source.installingPackageName
    } else {
        packages.getInstallerPackageName(name)
    }
    val info = packages.getPackageInfo(name, 0)
    return isFreshPlayInstall(
        installer,
        info.firstInstallTime,
        info.lastUpdateTime,
        System.currentTimeMillis(),
    )
}

internal fun isFreshPlayInstall(
    installer: String?,
    firstInstallTime: Long,
    lastUpdateTime: Long,
    now: Long,
): Boolean =
    installer == "com.android.vending" &&
        firstInstallTime > 0 &&
        lastUpdateTime == firstInstallTime &&
        now >= firstInstallTime &&
        now - firstInstallTime < 60 * 60 * 1000L

private enum class PlayReferrerDiagnostic {
    OK, FEATURE_NOT_SUPPORTED, DEVELOPER_ERROR, TRANSIENT, TIMEOUT,
    READ_ERROR, DISCONNECTED, CONNECT_ERROR,
}

private fun readPlayInstallReferrer(
    context: Context,
    result: MethodChannel.Result,
    diagnostics: Boolean,
) {
    val client = InstallReferrerClient.newBuilder(context).build()
    val main = Handler(Looper.getMainLooper())
    var finished = false
    lateinit var timeout: Runnable

    fun diagnose(state: PlayReferrerDiagnostic) {
        if (diagnostics) runCatching { Log.i("DopmiAcquisition", "native=${state.name}") }
    }

    fun finish(details: Map<String, Any>? = null, retryable: Boolean = false) {
        if (finished) return
        finished = true
        main.removeCallbacks(timeout)
        runCatching { client.endConnection() }
        if (retryable) {
            result.error("play_referrer_unavailable", null, null)
        } else {
            result.success(details)
        }
    }

    timeout = Runnable {
        diagnose(PlayReferrerDiagnostic.TIMEOUT)
        finish(retryable = true)
    }
    main.postDelayed(timeout, 5000)
    try {
        client.startConnection(object : InstallReferrerStateListener {
            override fun onInstallReferrerSetupFinished(responseCode: Int) {
                main.post {
                    if (finished) return@post
                    when (responseCode) {
                        InstallReferrerClient.InstallReferrerResponse.OK -> {
                            diagnose(PlayReferrerDiagnostic.OK)
                            try {
                                val details = client.installReferrer
                                val serverClick = details.referrerClickTimestampServerSeconds
                                val serverInstall = details.installBeginTimestampServerSeconds
                                // Compare both timestamps from the same clock.
                                val useServerTime = serverClick > 0 && serverInstall > 0
                                finish(
                                    mapOf(
                                        "referrer" to details.installReferrer,
                                        "clickedAtSeconds" to if (useServerTime) {
                                            serverClick
                                        } else {
                                            details.referrerClickTimestampSeconds
                                        },
                                        "installedAtSeconds" to if (useServerTime) {
                                            serverInstall
                                        } else {
                                            details.installBeginTimestampSeconds
                                        },
                                    ),
                                )
                            } catch (_: Exception) {
                                diagnose(PlayReferrerDiagnostic.READ_ERROR)
                                finish(retryable = true)
                            }
                        }
                        InstallReferrerClient.InstallReferrerResponse.FEATURE_NOT_SUPPORTED -> {
                            diagnose(PlayReferrerDiagnostic.FEATURE_NOT_SUPPORTED)
                            finish()
                        }
                        InstallReferrerClient.InstallReferrerResponse.DEVELOPER_ERROR -> {
                            diagnose(PlayReferrerDiagnostic.DEVELOPER_ERROR)
                            finish()
                        }
                        else -> {
                            diagnose(PlayReferrerDiagnostic.TRANSIENT)
                            finish(retryable = true)
                        }
                    }
                }
            }

            override fun onInstallReferrerServiceDisconnected() {
                main.post {
                    if (!finished) {
                        diagnose(PlayReferrerDiagnostic.DISCONNECTED)
                        finish(retryable = true)
                    }
                }
            }
        })
    } catch (_: Exception) {
        diagnose(PlayReferrerDiagnostic.CONNECT_ERROR)
        finish(retryable = true)
    }
}
