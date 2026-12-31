package org.engineering4sport.cm4s.streaming

import android.Manifest
import android.app.Activity
import android.content.ContentValues
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.graphics.ImageFormat
import android.graphics.Rect
import android.graphics.YuvImage
import android.hardware.camera2.CameraCharacteristics
import android.hardware.camera2.CameraManager
import android.media.MediaScannerConnection
import android.net.Uri
import android.os.Build
import android.os.Environment
import android.os.Handler
import android.os.Looper
import android.provider.MediaStore
import android.util.Log
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.embedding.engine.plugins.activity.ActivityAware
import io.flutter.embedding.engine.plugins.activity.ActivityPluginBinding
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel
import io.flutter.view.TextureRegistry
import java.io.ByteArrayOutputStream
import java.io.File
import java.io.FileInputStream
import java.util.concurrent.atomic.AtomicBoolean
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.launch

/**
 * Sport-agnostic Flutter Android Plugin for CameraMobile4Sport (`cm4s_streaming`).
 *
 * Exposes the 7 hardware channels (YUV converter, RootEncoder live stream bridge,
 * stream events, low-res PBO preview frames, power guard / Foreground Service,
 * MediaStore public video storage, and safe FLAG_ACTIVITY_NEW_TASK share sheet).
 *
 * Domain-specific scoreboard rendering is injected via [Cm4sStreamingRegistry.configure].
 */
class Cm4sStreamingPlugin : FlutterPlugin, ActivityAware {

    companion object {
        private const val TAG = "Cm4sStreamingPlugin"
        private const val NOTIFICATION_PERMISSION_REQ_CODE = 4103
        private const val RECORD_AUDIO_PERMISSION_REQ_CODE = 4104
    }

    private lateinit var applicationContext: Context
    private var activity: Activity? = null
    private val mainHandler = Handler(Looper.getMainLooper())

    private var yuvChannel: MethodChannel? = null
    private var liveStreamChannel: MethodChannel? = null
    private var streamEventChannel: EventChannel? = null
    private var previewFrameEventChannel: EventChannel? = null
    private var powerGuardChannel: MethodChannel? = null
    private var mediaStorageChannel: MethodChannel? = null
    private var shareChannel: MethodChannel? = null

    private var backgroundScope = CoroutineScope(Dispatchers.IO + SupervisorJob())
    private var yuvScope = CoroutineScope(Dispatchers.Default + SupervisorJob())
    private val yuvConverterLock = Any()
    private var yuvScratchDownsample: ByteArray = ByteArray(0)
    private var yuvScratchRotated: ByteArray = ByteArray(0)
    private val yuvJpegOut = ByteArrayOutputStream(65536)

    private var textureRegistry: TextureRegistry? = null
    private var streamService: RootEncoderLiveStreamService? = null
    private var previewSurfaceProducer: TextureRegistry.SurfaceProducer? = null
    private var eventSink: EventChannel.EventSink? = null
    @Volatile
    private var previewFrameSink: EventChannel.EventSink? = null
    private val previewFrameUiPending = AtomicBoolean(false)

    @Volatile
    private var nativeMediaKeepAlive = false
    @Volatile
    private var flutterKeepAlive = false
    @Volatile
    private var flutterKeepAliveWithCameraMic = false
    private var lastKeepAliveTitle = Cm4sStreamingRegistry.defaultKeepAliveTitle
    private var lastKeepAliveSubtitle = Cm4sStreamingRegistry.defaultKeepAliveSubtitle

    private fun runOnMain(action: () -> Unit) {
        if (Looper.myLooper() == Looper.getMainLooper()) {
            action()
        } else {
            mainHandler.post(action)
        }
    }

    private fun ensurePreviewSurfaceProducer(): TextureRegistry.SurfaceProducer? {
        previewSurfaceProducer?.let { return it }
        val registry = textureRegistry ?: return null
        val producer = try {
            registry.createSurfaceProducer()
        } catch (e: Exception) {
            Log.w(TAG, "createSurfaceProducer warning: ${e.message}")
            null
        }
        previewSurfaceProducer = producer
        if (producer != null) {
            streamService?.setSharedPreviewSurfaceProducer(producer)
        }
        return producer
    }

    @Synchronized
    private fun ensureStreamService(): RootEncoderLiveStreamService {
        streamService?.let { return it }
        val service = RootEncoderLiveStreamService(
            context = applicationContext,
            rendererFactory = Cm4sStreamingRegistry.overlayRendererFactory
        ).apply {
            previewSurfaceProducer?.let { setSharedPreviewSurfaceProducer(it) }
            onStatusEvent = { status, details ->
                runOnMain {
                    val payload = mutableMapOf<String, Any>("status" to status)
                    previewSurfaceProducer?.id()?.let { payload["previewTextureId"] = it }
                    details?.let { payload.putAll(it) }
                    eventSink?.success(payload)
                }
            }
            onPreviewJpegFrame = { jpegBytes ->
                if (previewFrameSink != null && previewFrameUiPending.compareAndSet(false, true)) {
                    runOnMain {
                        try {
                            previewFrameSink?.success(jpegBytes)
                        } catch (_: Exception) {
                        } finally {
                            previewFrameUiPending.set(false)
                        }
                    }
                }
            }
        }
        streamService = service
        return service
    }

    override fun onAttachedToEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        applicationContext = binding.applicationContext
        textureRegistry = binding.textureRegistry
        lastKeepAliveTitle = Cm4sStreamingRegistry.defaultKeepAliveTitle
        lastKeepAliveSubtitle = Cm4sStreamingRegistry.defaultKeepAliveSubtitle
        backgroundScope = CoroutineScope(Dispatchers.IO + SupervisorJob())
        yuvScope = CoroutineScope(Dispatchers.Default + SupervisorJob())

        val ns = Cm4sStreamingRegistry.channelNamespace
        val messenger = binding.binaryMessenger

        // 1. YUV converter channel
        yuvChannel = MethodChannel(messenger, "$ns/yuv_converter").apply {
            setMethodCallHandler { call, result ->
                handleYuvMethodCall(call.method, call.arguments, call, result)
            }
        }

        // 2. RootEncoder Hardware Live Stream Engine channels (lazy-initialized on demand)
        streamEventChannel = EventChannel(messenger, "$ns/stream_events").apply {
            setStreamHandler(object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                    eventSink = events
                }

                override fun onCancel(arguments: Any?) {
                    eventSink = null
                }
            })
        }

        previewFrameEventChannel = EventChannel(messenger, "$ns/preview_frames").apply {
            setStreamHandler(object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                    previewFrameSink = events
                }

                override fun onCancel(arguments: Any?) {
                    previewFrameSink = null
                    streamService?.configureLivePreviewStream(enabled = false)
                }
            })
        }

        liveStreamChannel = MethodChannel(messenger, "$ns/live_stream_bridge").apply {
            setMethodCallHandler { call, result ->
                handleLiveStreamMethodCall(call, result)
            }
        }

        // 3. Power Guard & Foreground KeepAlive Service
        powerGuardChannel = MethodChannel(messenger, "$ns/power_guard").apply {
            setMethodCallHandler { call, result ->
                handlePowerGuardMethodCall(call, result)
            }
        }

        // 4. Public MediaStore Storage
        mediaStorageChannel = MethodChannel(messenger, "$ns/media_storage").apply {
            setMethodCallHandler { call, result ->
                handleMediaStorageMethodCall(call, result)
            }
        }

        // 5. Dedicated Android Share Sheet (FLAG_ACTIVITY_NEW_TASK)
        shareChannel = MethodChannel(messenger, "$ns/share").apply {
            setMethodCallHandler { call, result ->
                handleShareMethodCall(call, result)
            }
        }
    }

    override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        yuvChannel?.setMethodCallHandler(null)
        liveStreamChannel?.setMethodCallHandler(null)
        streamEventChannel?.setStreamHandler(null)
        previewFrameEventChannel?.setStreamHandler(null)
        powerGuardChannel?.setMethodCallHandler(null)
        mediaStorageChannel?.setMethodCallHandler(null)
        shareChannel?.setMethodCallHandler(null)

        activity?.let { SystemPowerHelper.setScreenDimmed(it, false) }
        BroadcastKeepAliveService.stop(applicationContext)
        try {
            streamService?.release()
        } catch (_: Exception) {}
        streamService = null
        try {
            previewSurfaceProducer?.setCallback(null)
            previewSurfaceProducer?.release()
        } catch (_: Exception) {}
        previewSurfaceProducer = null
        textureRegistry = null
        eventSink = null
        previewFrameSink = null
        yuvScope.cancel()
        backgroundScope.cancel()
    }

    override fun onAttachedToActivity(binding: ActivityPluginBinding) {
        activity = binding.activity
    }

    override fun onDetachedFromActivityForConfigChanges() {
        activity = null
    }

    override fun onReattachedToActivityForConfigChanges(binding: ActivityPluginBinding) {
        activity = binding.activity
    }

    override fun onDetachedFromActivity() {
        activity?.let { SystemPowerHelper.setScreenDimmed(it, false) }
        activity = null
    }

    // =========================================================================
    // LIVE STREAM BRIDGE HANDLER
    // =========================================================================

    private fun handleLiveStreamMethodCall(
        call: io.flutter.plugin.common.MethodCall,
        result: MethodChannel.Result
    ) {
        when (call.method) {
            "getPreviewTextureId" -> {
                result.success(ensurePreviewSurfaceProducer()?.id())
            }

            "initializeStream", "initialize" -> {
                val width = call.argument<Int>("width") ?: 1920
                val height = call.argument<Int>("height") ?: 1080
                val fps = call.argument<Int>("fps") ?: 30
                val videoBitrate = call.argument<Int>("videoBitrate")
                    ?: call.argument<Int>("bitrate")
                    ?: 6_800_000
                val audioBitrate = call.argument<Int>("audioBitrate") ?: 128_000
                val gopSeconds = (call.argument<Double>("gopSeconds") ?: 2.0).toFloat()
                val audioSampleRate = call.argument<Int>("audioSampleRate") ?: 48_000
                val audioChannels = call.argument<Int>("audioChannels") ?: 2
                val anchorPosition = call.argument<String>("anchorPosition")
                val isPortrait = call.argument<Boolean>("isPortrait")

                ensurePreviewSurfaceProducer()
                backgroundScope.launch {
                    val service = ensureStreamService()
                    service.initialize(
                        width = width,
                        height = height,
                        fps = fps,
                        videoBitrate = videoBitrate,
                        audioBitrate = audioBitrate,
                        gopSeconds = gopSeconds,
                        audioSampleRate = audioSampleRate,
                        audioChannels = audioChannels,
                        isPortrait = isPortrait
                    )
                    if (!anchorPosition.isNullOrBlank()) {
                        service.setScoreboardPosition(anchorPosition)
                    }
                    runOnMain { result.success(true) }
                }
            }

            "validateEncoderCapabilities" -> {
                backgroundScope.launch {
                    val caps = ensureStreamService().validateEncoderCapabilities()
                    runOnMain { result.success(caps) }
                }
            }

            "startStream" -> {
                val rtmpUrl = call.argument<String>("rtmpUrl") ?: ""
                val streamKey = call.argument<String>("streamKey") ?: ""
                val width = call.argument<Int>("width") ?: 1920
                val height = call.argument<Int>("height") ?: 1080
                val bitrate = call.argument<Int>("bitrate")
                    ?: call.argument<Int>("videoBitrate")
                    ?: 6_800_000
                val fps = call.argument<Int>("fps") ?: 30
                val isPortrait = call.argument<Boolean>("isPortrait")
                val scoreboardMap = call.argument<Map<String, Any?>>("scoreboard")

                ensurePreviewSurfaceProducer()
                requestRecordAudioPermissionIfNeeded()
                backgroundScope.launch {
                    val service = ensureStreamService()
                    scoreboardMap?.let { service.updateScoreboardPayload(it) }
                    updateKeepAliveState(
                        nativeActive = true,
                        title = Cm4sStreamingRegistry.defaultKeepAliveTitle,
                        subtitle = "Aktywna transmisja wideo (${width}x${height} @ ${fps}fps)"
                    )
                    service.startStream(
                        rtmpUrl = rtmpUrl,
                        streamKey = streamKey,
                        width = width,
                        height = height,
                        bitrate = bitrate,
                        fps = fps,
                        isPortrait = isPortrait,
                        onSuccess = {
                            runOnMain { result.success(true) }
                        },
                        onError = { err ->
                            val stillBusy = service.isStreaming() || service.isRecording()
                            updateKeepAliveState(nativeActive = stillBusy)
                            runOnMain { result.error("STREAM_FAILED", err, null) }
                        }
                    )
                }
            }

            "stopStream" -> {
                backgroundScope.launch {
                    streamService?.stopStream()
                    val stillRecording = streamService?.isRecording() == true
                    updateKeepAliveState(
                        nativeActive = stillRecording,
                        title = if (stillRecording) Cm4sStreamingRegistry.defaultKeepAliveTitle else null,
                        subtitle = if (stillRecording) "Trwa lokalny zapis wideo MP4" else null
                    )
                    runOnMain { result.success(true) }
                }
            }

            "startRecord" -> {
                val filePath = call.argument<String>("filePath") ?: ""
                val width = call.argument<Int>("width")
                val height = call.argument<Int>("height")
                val fps = call.argument<Int>("fps")
                val bitrate = call.argument<Int>("bitrate")
                    ?: call.argument<Int>("videoBitrate")
                val isPortrait = call.argument<Boolean>("isPortrait")
                val burnScoreboard = call.argument<Boolean>("burnScoreboard") ?: true
                if (filePath.isEmpty()) {
                    result.error("INVALID_ARGS", "Missing filePath", null)
                    return
                }
                ensurePreviewSurfaceProducer()
                backgroundScope.launch {
                    val service = ensureStreamService()
                    updateKeepAliveState(
                        nativeActive = true,
                        title = Cm4sStreamingRegistry.defaultKeepAliveTitle,
                        subtitle = "Ochrona ciągłości zapisu i strumienia wideo"
                    )
                    service.startRecord(
                        filePath = filePath,
                        width = width,
                        height = height,
                        fps = fps,
                        bitrate = bitrate,
                        isPortrait = isPortrait,
                        burnScoreboard = burnScoreboard,
                        onSuccess = {
                            runOnMain { result.success(true) }
                        },
                        onError = { err ->
                            val stillBusy = service.isStreaming() || service.isRecording()
                            updateKeepAliveState(nativeActive = stillBusy)
                            runOnMain { result.error("RECORD_FAILED", err, null) }
                        }
                    )
                }
            }

            "stopRecord" -> {
                backgroundScope.launch {
                    streamService?.stopRecord(
                        onSuccess = { path ->
                            val stillStreaming = streamService?.isStreaming() == true
                            updateKeepAliveState(
                                nativeActive = stillStreaming,
                                title = if (stillStreaming) Cm4sStreamingRegistry.defaultKeepAliveTitle else null,
                                subtitle = if (stillStreaming) "Aktywna transmisja wideo" else null
                            )
                            runOnMain { result.success(path) }
                        },
                        onError = { err ->
                            runOnMain { result.error("STOP_RECORD_FAILED", err, null) }
                        }
                    )
                }
            }

            "isRecording" -> result.success(streamService?.isRecording() ?: false)
            "isStreaming" -> result.success(streamService?.isStreaming() ?: false)

            "reconfigureFps" -> {
                val fps = call.argument<Int>("fps") ?: 30
                backgroundScope.launch {
                    val success = streamService?.reconfigureFps(fps) ?: false
                    runOnMain { result.success(success) }
                }
            }

            "reconfigureStream" -> {
                val width = call.argument<Int>("width")
                val height = call.argument<Int>("height")
                val fps = call.argument<Int>("fps") ?: 30
                val bitrate = call.argument<Int>("bitrate")
                    ?: call.argument<Int>("videoBitrate")
                val isPortrait = call.argument<Boolean>("isPortrait")
                backgroundScope.launch {
                    val success = streamService?.reconfigureStream(
                        width = width,
                        height = height,
                        fps = fps,
                        bitrate = bitrate,
                        isPortrait = isPortrait
                    ) ?: false
                    runOnMain { result.success(success) }
                }
            }

            "updateScoreboardData", "updateScoreboard" -> {
                @Suppress("UNCHECKED_CAST")
                val map = (call.argument<Map<String, Any?>>("data"))
                    ?: (call.arguments as? Map<String, Any?>)
                if (map != null) {
                    backgroundScope.launch {
                        ensureStreamService().updateScoreboardPayload(map)
                        runOnMain { result.success(true) }
                    }
                } else {
                    result.error("INVALID_ARGS", "Missing scoreboard data map", null)
                }
            }

            "setScoreboardPosition" -> {
                val position = call.argument<String>("position")
                    ?: (call.arguments as? String)
                    ?: "topLeft"
                backgroundScope.launch {
                    ensureStreamService().setScoreboardPosition(position)
                    runOnMain { result.success(true) }
                }
            }

            "setScoreboardStyle" -> {
                val style = call.argument<String>("style")
                    ?: (call.arguments as? String)
                    ?: "tvProBroadcast"
                backgroundScope.launch {
                    ensureStreamService().setScoreboardStyle(style)
                    runOnMain { result.success(true) }
                }
            }

            "updateScoreboardOverlayBitmap" -> {
                val bytes = call.argument<ByteArray>("bitmapBytes")
                val width = call.argument<Int>("width") ?: 0
                val height = call.argument<Int>("height") ?: 0
                val anchor = call.argument<String>("anchorPosition") ?: "topLeft"
                if (bytes != null && bytes.isNotEmpty()) {
                    backgroundScope.launch {
                        streamService?.updateScoreboardOverlayBitmap(bytes, width, height, anchor)
                        runOnMain { result.success(true) }
                    }
                } else {
                    result.error("INVALID_ARGS", "Missing bitmap bytes", null)
                }
            }

            "switchCamera" -> {
                backgroundScope.launch {
                    streamService?.switchCamera()
                    runOnMain { result.success(true) }
                }
            }

            "updateOrientation" -> {
                val isPortrait = call.argument<Boolean>("isPortrait") ?: false
                backgroundScope.launch {
                    ensureStreamService().updateOrientation(isPortrait)
                    runOnMain { result.success(true) }
                }
            }

            "setOverlayVisibility" -> {
                val visible = call.argument<Boolean>("visible") ?: true
                backgroundScope.launch {
                    ensureStreamService().setOverlayVisibility(visible)
                    runOnMain { result.success(true) }
                }
            }

            "setOverlayScale" -> {
                val scale = (call.argument<Number>("scale")?.toFloat() ?: 1.0f).coerceIn(0.5f, 2.0f)
                backgroundScope.launch {
                    ensureStreamService().setOverlayScale(scale)
                    runOnMain { result.success(true) }
                }
            }

            "setAudioMuted" -> {
                val muted = call.argument<Boolean>("muted") ?: false
                backgroundScope.launch {
                    ensureStreamService().setAudioMuted(muted)
                    runOnMain { result.success(true) }
                }
            }

            "setZoom" -> {
                val zoom = (call.argument<Number>("zoom")?.toFloat() ?: 1.0f).coerceIn(0.4f, 10.0f)
                backgroundScope.launch {
                    streamService?.setZoom(zoom)
                    runOnMain { result.success(true) }
                }
            }

            "getZoomRange" -> {
                val range = streamService?.getZoomRange()
                if (range != null) {
                    result.success(
                        mapOf("min" to range.first.toDouble(), "max" to range.second.toDouble())
                    )
                } else {
                    result.success(null)
                }
            }

            "getCameraZoomCapabilities" -> {
                backgroundScope.launch {
                    val caps = queryCameraZoomCapabilities()
                    runOnMain { result.success(caps) }
                }
            }

            "switchCameraById" -> {
                val cameraId = call.argument<String>("cameraId")
                if (!cameraId.isNullOrEmpty()) {
                    backgroundScope.launch {
                        streamService?.switchCameraById(cameraId)
                        runOnMain { result.success(true) }
                    }
                } else {
                    result.success(false)
                }
            }

            "setTorch" -> {
                val enabled = call.argument<Boolean>("enabled") ?: false
                backgroundScope.launch {
                    streamService?.setTorch(enabled)
                    runOnMain { result.success(true) }
                }
            }

            "setVideoStabilization" -> {
                val enabled = call.argument<Boolean>("enabled") ?: true
                backgroundScope.launch {
                    streamService?.setVideoStabilization(enabled)
                    runOnMain { result.success(true) }
                }
            }

            "setExposureCompensation" -> {
                val steps = call.argument<Int>("steps") ?: 0
                backgroundScope.launch {
                    streamService?.setExposureCompensation(steps)
                    runOnMain { result.success(true) }
                }
            }

            "setExposureLock" -> {
                val locked = call.argument<Boolean>("locked") ?: false
                backgroundScope.launch {
                    streamService?.setExposureLock(locked)
                    runOnMain { result.success(true) }
                }
            }

            "setFocusLock" -> {
                val locked = call.argument<Boolean>("locked") ?: false
                backgroundScope.launch {
                    streamService?.setFocusLock(locked)
                    runOnMain { result.success(true) }
                }
            }

            "applyNativeCameraSettings" -> {
                val stabilizationEnabled = call.argument<Boolean>("stabilizationEnabled")
                val exposureSteps = call.argument<Int>("exposureSteps")
                val exposureLocked = call.argument<Boolean>("exposureLocked")
                val focusLocked = call.argument<Boolean>("focusLocked")
                val zoom = call.argument<Number>("zoom")?.toFloat()
                backgroundScope.launch {
                    ensureStreamService().applyNativeCameraSettings(
                        stabilizationEnabled = stabilizationEnabled,
                        exposureSteps = exposureSteps,
                        exposureLocked = exposureLocked,
                        focusLocked = focusLocked,
                        zoom = zoom
                    )
                    runOnMain { result.success(true) }
                }
            }

            "getNativeCameraCapabilities" -> {
                backgroundScope.launch {
                    val caps = queryNativeCameraCapabilities()
                    runOnMain { result.success(caps) }
                }
            }

            "capturePreviewJpeg" -> {
                val quality = call.argument<Int>("quality") ?: 55
                val maxWidth = call.argument<Int>("maxWidth") ?: 854
                val service = streamService
                if (service == null) {
                    result.success(null)
                } else {
                    service.capturePreviewJpeg(quality, maxWidth) { bytes ->
                        runOnMain { result.success(bytes) }
                    }
                }
            }

            "configureLivePreviewStream" -> {
                val enabled = call.argument<Boolean>("enabled") ?: false
                val targetFps = call.argument<Int>("targetFps") ?: 10
                val maxWidth = call.argument<Int>("maxWidth") ?: 480
                val quality = call.argument<Int>("quality") ?: 42
                if (enabled || streamService != null) {
                    ensureStreamService().configureLivePreviewStream(
                        enabled = enabled,
                        targetFps = targetFps,
                        maxWidth = maxWidth,
                        quality = quality
                    )
                }
                result.success(true)
            }

            else -> result.notImplemented()
        }
    }

    // =========================================================================
    // POWER GUARD, MEDIA STORAGE & SHARE HANDLERS
    // =========================================================================

    private fun handlePowerGuardMethodCall(
        call: io.flutter.plugin.common.MethodCall,
        result: MethodChannel.Result
    ) {
        when (call.method) {
            "startKeepAlive" -> {
                val withCameraMic = call.argument<Boolean>("withCameraMic") ?: false
                val title = call.argument<String>("title")
                    ?: Cm4sStreamingRegistry.defaultKeepAliveTitle
                val subtitle = call.argument<String>("subtitle")
                    ?: Cm4sStreamingRegistry.defaultKeepAliveSubtitle
                requestNotificationPermissionIfNeeded()
                updateKeepAliveState(
                    flutterActive = true,
                    flutterWithCameraMic = withCameraMic,
                    title = title,
                    subtitle = subtitle
                )
                result.success(true)
            }

            "stopKeepAlive" -> {
                updateKeepAliveState(flutterActive = false, flutterWithCameraMic = false)
                result.success(true)
            }

            "isIgnoringBatteryOptimizations" -> {
                result.success(SystemPowerHelper.isIgnoringBatteryOptimizations(applicationContext))
            }

            "openBatteryOptimizationSettings" -> {
                val ctx: Context = activity ?: applicationContext
                result.success(SystemPowerHelper.openBatteryOptimizationSettings(ctx))
            }

            "getDeviceHealth" -> {
                result.success(SystemPowerHelper.getDeviceHealth(applicationContext))
            }

            "setScreenDimmed" -> {
                val dimmed = call.argument<Boolean>("dimmed") ?: false
                activity?.let { SystemPowerHelper.setScreenDimmed(it, dimmed) }
                result.success(true)
            }

            "forceStopKeepAlive" -> {
                flutterKeepAlive = false
                flutterKeepAliveWithCameraMic = false
                nativeMediaKeepAlive = false
                activity?.let { SystemPowerHelper.setScreenDimmed(it, false) }
                BroadcastKeepAliveService.stop(applicationContext)
                try {
                    streamService?.release()
                } catch (_: Exception) {}
                streamService = null
                try {
                    previewSurfaceProducer?.setCallback(null)
                    previewSurfaceProducer?.release()
                } catch (_: Exception) {}
                previewSurfaceProducer = null
                result.success(true)
            }

            "closeApp" -> {
                result.success(true)
                runOnMain {
                    val act = activity ?: return@runOnMain
                    try {
                        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.LOLLIPOP) {
                            act.finishAndRemoveTask()
                        } else {
                            act.finish()
                        }
                    } catch (_: Exception) {
                        act.finish()
                    }
                }
            }

            else -> result.notImplemented()
        }
    }

    private fun handleMediaStorageMethodCall(
        call: io.flutter.plugin.common.MethodCall,
        result: MethodChannel.Result
    ) {
        when (call.method) {
            "saveVideoToMediaStore" -> {
                val sourcePath = call.argument<String>("sourcePath") ?: ""
                val relativePath = call.argument<String>("relativePath")
                    ?: Cm4sStreamingRegistry.defaultStorageRelativePath
                val displayName = call.argument<String>("displayName") ?: File(sourcePath).name
                val deleteSource = call.argument<Boolean>("deleteSource") ?: true
                if (sourcePath.isEmpty() || !File(sourcePath).exists()) {
                    result.error("SOURCE_MISSING", "Source video file does not exist: $sourcePath", null)
                    return
                }
                backgroundScope.launch {
                    try {
                        val saved = saveVideoToPublicMediaStore(
                            sourceFile = File(sourcePath),
                            relativePath = relativePath,
                            displayName = displayName,
                            deleteSource = deleteSource
                        )
                        runOnMain { result.success(saved) }
                    } catch (e: Exception) {
                        Log.e(TAG, "saveVideoToMediaStore failed: ${e.message}", e)
                        runOnMain { result.error("MEDIA_STORE_ERROR", e.message, null) }
                    }
                }
            }

            "moveMediaStoreVideo" -> {
                val uriStr = call.argument<String>("uri") ?: ""
                val targetRelativePath = call.argument<String>("targetRelativePath")
                    ?: Cm4sStreamingRegistry.defaultStorageRelativePath
                val displayName = call.argument<String>("displayName") ?: ""
                if (uriStr.isEmpty()) {
                    result.error("INVALID_ARGS", "Missing uri", null)
                    return
                }
                backgroundScope.launch {
                    try {
                        val moved = movePublicMediaStoreVideo(uriStr, targetRelativePath, displayName)
                        runOnMain { result.success(moved) }
                    } catch (e: Exception) {
                        Log.e(TAG, "moveMediaStoreVideo failed: ${e.message}", e)
                        runOnMain { result.error("MEDIA_STORE_MOVE_ERROR", e.message, null) }
                    }
                }
            }

            "deleteMediaStoreUri" -> {
                val uriStr = call.argument<String>("uri") ?: ""
                if (uriStr.isEmpty()) {
                    result.success(false)
                    return
                }
                backgroundScope.launch {
                    try {
                        val deleted = applicationContext.contentResolver
                            .delete(Uri.parse(uriStr), null, null) > 0
                        runOnMain { result.success(deleted) }
                    } catch (_: Exception) {
                        runOnMain { result.success(false) }
                    }
                }
            }

            else -> result.notImplemented()
        }
    }

    private fun handleShareMethodCall(
        call: io.flutter.plugin.common.MethodCall,
        result: MethodChannel.Result
    ) {
        when (call.method) {
            "shareText" -> {
                val text = call.argument<String>("text")
                val subject = call.argument<String>("subject")
                val title = call.argument<String>("title") ?: "Udostępnij transmisję"
                if (text.isNullOrBlank()) {
                    result.error("INVALID_ARGS", "Missing text to share", null)
                    return
                }
                try {
                    val sendIntent = Intent(Intent.ACTION_SEND).apply {
                        type = "text/plain"
                        putExtra(Intent.EXTRA_TEXT, text)
                        if (!subject.isNullOrBlank()) {
                            putExtra(Intent.EXTRA_SUBJECT, subject)
                        }
                    }
                    val chooserIntent = Intent.createChooser(sendIntent, title).apply {
                        addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                    }
                    applicationContext.startActivity(chooserIntent)
                    result.success(true)
                } catch (e: Exception) {
                    Log.e(TAG, "shareText failed: ${e.message}", e)
                    result.error("SHARE_FAILED", e.message, null)
                }
            }

            else -> result.notImplemented()
        }
    }

    // =========================================================================
    // YUV CONVERTER
    // =========================================================================

    private fun handleYuvMethodCall(
        method: String,
        arguments: Any?,
        call: io.flutter.plugin.common.MethodCall,
        result: MethodChannel.Result
    ) {
        when (method) {
            "convertNv21ToJpeg" -> {
                val nv21 = call.argument<ByteArray>("nv21")
                    ?: return result.error("INVALID_ARGS", "Missing nv21", null)
                val width = call.argument<Int>("width")
                    ?: return result.error("INVALID_ARGS", "Missing width", null)
                val height = call.argument<Int>("height")
                    ?: return result.error("INVALID_ARGS", "Missing height", null)
                val quality = call.argument<Int>("quality") ?: 60
                val rotationDegrees = call.argument<Int>("rotationDegrees") ?: 0
                val mirrorHorizontal = call.argument<Boolean>("mirrorHorizontal") ?: false

                yuvScope.launch {
                    try {
                        val jpegBytes = synchronized(yuvConverterLock) {
                            val step = resolvePreviewDownsampleStep(width)
                            val outW = (width / step) and -2
                            val outH = (height / step) and -2
                            val expectedSize = outW * outH * 3 / 2
                            val finalNv21 = downsampleDirectNv21(nv21, width, height, step, outW, outH, expectedSize)
                            compressNv21ToJpegWithRotation(
                                finalNv21, outW, outH, quality, rotationDegrees, mirrorHorizontal
                            )
                        }
                        runOnMain { result.success(jpegBytes) }
                    } catch (e: Exception) {
                        Log.e(TAG, "convertNv21ToJpeg failed: ${e.message}")
                        runOnMain { result.error("CONVERSION_FAILED", e.message, null) }
                    }
                }
            }

            "convertNv21TwoPlanesToJpeg" -> {
                val y = call.argument<ByteArray>("y")
                    ?: return result.error("INVALID_ARGS", "Missing y", null)
                val uv = call.argument<ByteArray>("uv")
                    ?: return result.error("INVALID_ARGS", "Missing uv", null)
                val width = call.argument<Int>("width")
                    ?: return result.error("INVALID_ARGS", "Missing width", null)
                val height = call.argument<Int>("height")
                    ?: return result.error("INVALID_ARGS", "Missing height", null)
                val yRowStride = call.argument<Int>("yRowStride") ?: width
                val uvRowStride = call.argument<Int>("uvRowStride") ?: width
                val quality = call.argument<Int>("quality") ?: 60
                val rotationDegrees = call.argument<Int>("rotationDegrees") ?: 0
                val mirrorHorizontal = call.argument<Boolean>("mirrorHorizontal") ?: false

                yuvScope.launch {
                    try {
                        val jpegBytes = synchronized(yuvConverterLock) {
                            val step = resolvePreviewDownsampleStep(width)
                            val outW = (width / step) and -2
                            val outH = (height / step) and -2
                            val expectedSize = outW * outH * 3 / 2
                            val nv21 = ensureScratchDownsample(expectedSize)
                            var pos = 0
                            if (step == 1) {
                                for (row in 0 until outH) {
                                    val srcPos = row * yRowStride
                                    if (srcPos < y.size) {
                                        val length = minOf(outW, y.size - srcPos)
                                        if (length > 0) System.arraycopy(y, srcPos, nv21, pos, length)
                                    }
                                    pos += outW
                                }
                                val uvHeight = outH / 2
                                for (row in 0 until uvHeight) {
                                    val srcPos = row * uvRowStride
                                    if (srcPos < uv.size) {
                                        val length = minOf(outW, uv.size - srcPos)
                                        if (length > 0) System.arraycopy(uv, srcPos, nv21, pos, length)
                                    }
                                    pos += outW
                                }
                            } else {
                                for (row in 0 until outH) {
                                    val srcRow = (row * step) * yRowStride
                                    for (col in 0 until outW) {
                                        val idx = srcRow + col * step
                                        nv21[pos++] = if (idx < y.size) y[idx] else 0
                                    }
                                }
                                val uvOutH = outH / 2
                                val uvOutW = outW / 2
                                for (row in 0 until uvOutH) {
                                    val srcRow = (row * step) * uvRowStride
                                    for (col in 0 until uvOutW) {
                                        val idx = srcRow + (col * step) * 2
                                        nv21[pos++] = if (idx < uv.size) uv[idx] else 0
                                        nv21[pos++] = if (idx + 1 < uv.size) uv[idx + 1] else 0
                                    }
                                }
                            }
                            compressNv21ToJpegWithRotation(
                                nv21, outW, outH, quality, rotationDegrees, mirrorHorizontal
                            )
                        }
                        runOnMain { result.success(jpegBytes) }
                    } catch (e: Exception) {
                        Log.e(TAG, "convertNv21TwoPlanesToJpeg failed: ${e.message}")
                        runOnMain { result.error("CONVERSION_FAILED", e.message, null) }
                    }
                }
            }

            "convertYuvToJpeg" -> {
                val directNv21 = call.argument<ByteArray>("nv21")
                val width = call.argument<Int>("width")
                    ?: return result.error("INVALID_ARGS", "Missing width", null)
                val height = call.argument<Int>("height")
                    ?: return result.error("INVALID_ARGS", "Missing height", null)
                val quality = call.argument<Int>("quality") ?: 60
                val rotationDegrees = call.argument<Int>("rotationDegrees") ?: 0
                val mirrorHorizontal = call.argument<Boolean>("mirrorHorizontal") ?: false

                if (directNv21 != null) {
                    yuvScope.launch {
                        try {
                            val jpegBytes = synchronized(yuvConverterLock) {
                                val step = resolvePreviewDownsampleStep(width)
                                val outW = (width / step) and -2
                                val outH = (height / step) and -2
                                val expectedSize = outW * outH * 3 / 2
                                val finalNv21 = downsampleDirectNv21(directNv21, width, height, step, outW, outH, expectedSize)
                                compressNv21ToJpegWithRotation(
                                    finalNv21, outW, outH, quality, rotationDegrees, mirrorHorizontal
                                )
                            }
                            runOnMain { result.success(jpegBytes) }
                        } catch (e: Exception) {
                            Log.e(TAG, "convertYuvToJpeg (direct NV21) failed: ${e.message}")
                            runOnMain { result.error("CONVERSION_FAILED", e.message, null) }
                        }
                    }
                    return
                }

                val y = call.argument<ByteArray>("y")
                    ?: return result.error("INVALID_ARGS", "Missing y", null)
                val u = call.argument<ByteArray>("u")
                    ?: return result.error("INVALID_ARGS", "Missing u", null)
                val v = call.argument<ByteArray>("v")
                    ?: return result.error("INVALID_ARGS", "Missing v", null)
                val yRowStride = call.argument<Int>("yRowStride") ?: width
                val uvRowStride = call.argument<Int>("uvRowStride") ?: width
                val uvPixelStride = call.argument<Int>("uvPixelStride") ?: 2

                yuvScope.launch {
                    try {
                        val jpegBytes = synchronized(yuvConverterLock) {
                            val step = resolvePreviewDownsampleStep(width)
                            val outW = (width / step) and -2
                            val outH = (height / step) and -2
                            val expectedSize = outW * outH * 3 / 2
                            val nv21 = ensureScratchDownsample(expectedSize)
                            var pos = 0
                            if (step == 1) {
                                for (row in 0 until outH) {
                                    val srcPos = row * yRowStride
                                    if (srcPos < y.size) {
                                        val length = minOf(outW, y.size - srcPos)
                                        if (length > 0) System.arraycopy(y, srcPos, nv21, pos, length)
                                    }
                                    pos += outW
                                }
                                val uvHeight = outH / 2
                                val uvWidth = outW / 2
                                for (row in 0 until uvHeight) {
                                    for (col in 0 until uvWidth) {
                                        val vIdx = row * uvRowStride + col * uvPixelStride
                                        val uIdx = row * uvRowStride + col * uvPixelStride
                                        nv21[pos++] = if (vIdx in v.indices) v[vIdx] else 0
                                        nv21[pos++] = if (uIdx in u.indices) u[uIdx] else 0
                                    }
                                }
                            } else {
                                for (row in 0 until outH) {
                                    val srcRow = (row * step) * yRowStride
                                    for (col in 0 until outW) {
                                        val idx = srcRow + col * step
                                        nv21[pos++] = if (idx < y.size) y[idx] else 0
                                    }
                                }
                                val uvOutH = outH / 2
                                val uvOutW = outW / 2
                                for (row in 0 until uvOutH) {
                                    val srcRow = (row * step) * uvRowStride
                                    for (col in 0 until uvOutW) {
                                        val idx = srcRow + (col * step) * uvPixelStride
                                        nv21[pos++] = if (idx in v.indices) v[idx] else 0
                                        nv21[pos++] = if (idx in u.indices) u[idx] else 0
                                    }
                                }
                            }
                            compressNv21ToJpegWithRotation(
                                nv21, outW, outH, quality, rotationDegrees, mirrorHorizontal
                            )
                        }
                        runOnMain { result.success(jpegBytes) }
                    } catch (e: Exception) {
                        Log.e(TAG, "convertYuvToJpeg failed: ${e.message}")
                        runOnMain { result.error("CONVERSION_FAILED", e.message, null) }
                    }
                }
            }

            else -> result.notImplemented()
        }
    }

    private fun downsampleDirectNv21(
        nv21: ByteArray,
        width: Int,
        height: Int,
        step: Int,
        outW: Int,
        outH: Int,
        expectedSize: Int
    ): ByteArray {
        if (step == 1) {
            if (nv21.size >= expectedSize) return nv21
            val dst = ensureScratchDownsample(expectedSize)
            System.arraycopy(nv21, 0, dst, 0, nv21.size)
            return dst
        }
        val dst = ensureScratchDownsample(expectedSize)
        var pos = 0
        for (row in 0 until outH) {
            val srcRow = (row * step) * width
            for (col in 0 until outW) {
                val idx = srcRow + col * step
                dst[pos++] = if (idx < nv21.size) nv21[idx] else 0
            }
        }
        val uvBase = width * height
        val uvOutH = outH / 2
        val uvOutW = outW / 2
        for (row in 0 until uvOutH) {
            val srcRow = uvBase + (row * step) * width
            for (col in 0 until uvOutW) {
                val idx = srcRow + (col * step) * 2
                dst[pos++] = if (idx < nv21.size) nv21[idx] else 0
                dst[pos++] = if (idx + 1 < nv21.size) nv21[idx + 1] else 0
            }
        }
        return dst
    }

    private fun requestRecordAudioPermissionIfNeeded() {
        val act = activity ?: return
        if (act.checkSelfPermission(Manifest.permission.RECORD_AUDIO) != PackageManager.PERMISSION_GRANTED) {
            try {
                act.requestPermissions(arrayOf(Manifest.permission.RECORD_AUDIO), RECORD_AUDIO_PERMISSION_REQ_CODE)
            } catch (_: Exception) {}
        }
    }

    private fun requestNotificationPermissionIfNeeded() {
        val act = activity ?: return
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            if (act.checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED) {
                try {
                    act.requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), NOTIFICATION_PERMISSION_REQ_CODE)
                } catch (_: Exception) {}
            }
        }
    }

    @Synchronized
    private fun updateKeepAliveState(
        nativeActive: Boolean? = null,
        flutterActive: Boolean? = null,
        flutterWithCameraMic: Boolean? = null,
        title: String? = null,
        subtitle: String? = null
    ) {
        if (nativeActive != null) nativeMediaKeepAlive = nativeActive
        if (flutterActive != null) flutterKeepAlive = flutterActive
        if (flutterWithCameraMic != null) flutterKeepAliveWithCameraMic = flutterWithCameraMic
        if (!title.isNullOrBlank()) lastKeepAliveTitle = title
        if (!subtitle.isNullOrBlank()) lastKeepAliveSubtitle = subtitle

        val shouldRun = nativeMediaKeepAlive || flutterKeepAlive
        if (shouldRun) {
            val withCameraMic = nativeMediaKeepAlive || flutterKeepAliveWithCameraMic
            BroadcastKeepAliveService.start(
                context = applicationContext,
                withCameraMic = withCameraMic,
                title = lastKeepAliveTitle,
                subtitle = lastKeepAliveSubtitle
            )
        } else {
            BroadcastKeepAliveService.stop(applicationContext)
        }
    }

    private fun resolvePreviewDownsampleStep(width: Int): Int {
        return when {
            width >= 1800 -> 3
            width > 960 -> 2
            else -> 1
        }
    }

    private fun ensureScratchDownsample(neededSize: Int): ByteArray {
        if (yuvScratchDownsample.size < neededSize) {
            yuvScratchDownsample = ByteArray(neededSize)
        }
        return yuvScratchDownsample
    }

    private fun ensureScratchRotated(neededSize: Int): ByteArray {
        if (yuvScratchRotated.size < neededSize) {
            yuvScratchRotated = ByteArray(neededSize)
        }
        return yuvScratchRotated
    }

    private fun compressNv21ToJpegWithRotation(
        nv21: ByteArray,
        width: Int,
        height: Int,
        quality: Int,
        rotationDegrees: Int,
        mirrorHorizontal: Boolean = false
    ): ByteArray {
        val rot = ((rotationDegrees % 360) + 360) % 360
        val finalNv21: ByteArray
        val finalW: Int
        val finalH: Int

        if (rot == 0 && !mirrorHorizontal) {
            finalNv21 = nv21
            finalW = width
            finalH = height
        } else {
            val swapDims = rot == 90 || rot == 270
            finalW = if (swapDims) height else width
            finalH = if (swapDims) width else height
            val dst = ensureScratchRotated(finalW * finalH * 3 / 2)

            for (y in 0 until height) {
                val srcRow = y * width
                for (x in 0 until width) {
                    var dstX: Int
                    val dstY: Int
                    when (rot) {
                        90 -> {
                            dstX = height - 1 - y
                            dstY = x
                        }
                        180 -> {
                            dstX = width - 1 - x
                            dstY = height - 1 - y
                        }
                        270 -> {
                            dstX = y
                            dstY = width - 1 - x
                        }
                        else -> {
                            dstX = x
                            dstY = y
                        }
                    }
                    if (mirrorHorizontal) dstX = finalW - 1 - dstX
                    val srcIdx = srcRow + x
                    val dstIdx = dstY * finalW + dstX
                    if (srcIdx < nv21.size && dstIdx in dst.indices) {
                        dst[dstIdx] = nv21[srcIdx]
                    }
                }
            }

            val srcUvBase = width * height
            val dstUvBase = finalW * finalH
            val srcUvW = width / 2
            val srcUvH = height / 2
            val dstUvW = finalW / 2
            for (cy in 0 until srcUvH) {
                val srcRow = srcUvBase + cy * width
                for (cx in 0 until srcUvW) {
                    var dstCx: Int
                    val dstCy: Int
                    when (rot) {
                        90 -> {
                            dstCx = srcUvH - 1 - cy
                            dstCy = cx
                        }
                        180 -> {
                            dstCx = srcUvW - 1 - cx
                            dstCy = srcUvH - 1 - cy
                        }
                        270 -> {
                            dstCx = cy
                            dstCy = srcUvW - 1 - cx
                        }
                        else -> {
                            dstCx = cx
                            dstCy = cy
                        }
                    }
                    if (mirrorHorizontal) dstCx = dstUvW - 1 - dstCx
                    val srcIdx = srcRow + cx * 2
                    val dstIdx = dstUvBase + dstCy * finalW + dstCx * 2
                    if (srcIdx + 1 < nv21.size && dstIdx + 1 < dst.size) {
                        dst[dstIdx] = nv21[srcIdx]
                        dst[dstIdx + 1] = nv21[srcIdx + 1]
                    }
                }
            }
            finalNv21 = dst
        }

        val yuvImage = YuvImage(finalNv21, ImageFormat.NV21, finalW, finalH, null)
        yuvJpegOut.reset()
        yuvImage.compressToJpeg(Rect(0, 0, finalW, finalH), quality, yuvJpegOut)
        return yuvJpegOut.toByteArray()
    }

    private fun queryNativeCameraCapabilities(): Map<String, Any?> {
        val base = queryCameraZoomCapabilities().toMutableMap()
        var supportsVideoStabilization = false
        var supportsOpticalStabilization = false
        var minExposureOffset = -2.0
        var maxExposureOffset = 2.0
        var exposureStep = 0.1
        var supports1080p60 = false
        var supports4k30 = false
        var supports4k60 = false

        try {
            val manager = applicationContext.getSystemService(Context.CAMERA_SERVICE) as CameraManager
            for (id in manager.cameraIdList) {
                val chars = manager.getCameraCharacteristics(id)
                val facing = chars.get(CameraCharacteristics.LENS_FACING)
                if (facing != CameraCharacteristics.LENS_FACING_BACK) continue

                val eisModes = chars.get(CameraCharacteristics.CONTROL_AVAILABLE_VIDEO_STABILIZATION_MODES)
                if (eisModes != null && eisModes.any {
                        it != android.hardware.camera2.CaptureRequest.CONTROL_VIDEO_STABILIZATION_MODE_OFF
                    }
                ) {
                    supportsVideoStabilization = true
                }
                val oisModes = chars.get(CameraCharacteristics.LENS_INFO_AVAILABLE_OPTICAL_STABILIZATION)
                if (oisModes != null && oisModes.any {
                        it != android.hardware.camera2.CaptureRequest.LENS_OPTICAL_STABILIZATION_MODE_OFF
                    }
                ) {
                    supportsOpticalStabilization = true
                }

                val aeRange = chars.get(CameraCharacteristics.CONTROL_AE_COMPENSATION_RANGE)
                val aeStep = chars.get(CameraCharacteristics.CONTROL_AE_COMPENSATION_STEP)
                if (aeRange != null && aeStep != null) {
                    val stepVal = aeStep.toDouble().let { if (it > 0.0) it else 0.1 }
                    exposureStep = stepVal
                    minExposureOffset = aeRange.lower * stepVal
                    maxExposureOffset = aeRange.upper * stepVal
                }

                val streamMap = chars.get(CameraCharacteristics.SCALER_STREAM_CONFIGURATION_MAP)
                if (streamMap != null) {
                    val sizes = streamMap.getOutputSizes(android.media.MediaRecorder::class.java)
                    if (sizes != null) {
                        for (sz in sizes) {
                            val minDurationNs = streamMap.getOutputMinFrameDuration(
                                android.media.MediaRecorder::class.java,
                                sz
                            )
                            val maxFps = if (minDurationNs > 0L) (1_000_000_000.0 / minDurationNs) else 30.0
                            if (sz.width >= 1920 && sz.height >= 1080 && maxFps >= 55.0) {
                                supports1080p60 = true
                            }
                            if (sz.width >= 3840 && sz.height >= 2160) {
                                supports4k30 = true
                                if (maxFps >= 55.0) supports4k60 = true
                            }
                        }
                    }
                }
                break
            }
        } catch (_: Exception) {}

        base["supportsVideoStabilization"] = supportsVideoStabilization
        base["supportsOpticalStabilization"] = supportsOpticalStabilization
        base["minExposureOffset"] = minExposureOffset
        base["maxExposureOffset"] = maxExposureOffset
        base["exposureStep"] = exposureStep
        base["supports1080p60"] = supports1080p60
        base["supports4k30"] = supports4k30
        base["supports4k60"] = supports4k60
        return base
    }

    private fun queryCameraZoomCapabilities(): Map<String, Any?> {
        var minZoom = 1.0
        var maxZoom = 8.0
        var hasUltraWide = false
        val ultraWideCameraId: String? = null
        val standardCameraId: String? = null

        try {
            val manager = applicationContext.getSystemService(Context.CAMERA_SERVICE) as CameraManager
            for (id in manager.cameraIdList) {
                val chars = manager.getCameraCharacteristics(id)
                val facing = chars.get(CameraCharacteristics.LENS_FACING)
                if (facing != CameraCharacteristics.LENS_FACING_BACK) continue

                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                    val range = chars.get(CameraCharacteristics.CONTROL_ZOOM_RATIO_RANGE)
                    if (range != null) {
                        minZoom = range.lower.toDouble()
                        maxZoom = range.upper.toDouble()
                        if (range.lower < 1.0f) hasUltraWide = true
                    }
                }
                if (maxZoom <= 1.0) {
                    val digitalMax = chars.get(CameraCharacteristics.SCALER_AVAILABLE_MAX_DIGITAL_ZOOM)
                    if (digitalMax != null && digitalMax > 1.0f) {
                        maxZoom = digitalMax.toDouble()
                    }
                }
                break
            }
        } catch (_: Exception) {}

        return mapOf(
            "minZoom" to minZoom,
            "maxZoom" to maxZoom,
            "hasUltraWide" to hasUltraWide,
            "ultraWideCameraId" to ultraWideCameraId,
            "standardCameraId" to standardCameraId
        )
    }

    private fun normalizeMediaRelativePath(raw: String): String {
        var clean = raw.trim().replace('\\', '/')
        while (clean.startsWith("/")) clean = clean.substring(1)
        while (clean.endsWith("/")) clean = clean.substring(0, clean.length - 1)
        if (clean.isEmpty()) return Cm4sStreamingRegistry.defaultStorageRelativePath
        if (!clean.startsWith("Movies/") && !clean.startsWith("DCIM/")) {
            clean = "Movies/$clean"
        }
        return clean
    }

    private fun saveVideoToPublicMediaStore(
        sourceFile: File,
        relativePath: String,
        displayName: String,
        deleteSource: Boolean
    ): Map<String, Any?> {
        val resolver = applicationContext.contentResolver
        val cleanRelPath = normalizeMediaRelativePath(relativePath)
        val safeName = if (displayName.endsWith(".mp4", ignoreCase = true)) displayName else "$displayName.mp4"
        val fileSize = sourceFile.length()

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            val values = ContentValues().apply {
                put(MediaStore.Video.Media.DISPLAY_NAME, safeName)
                put(MediaStore.Video.Media.MIME_TYPE, "video/mp4")
                put(MediaStore.Video.Media.RELATIVE_PATH, cleanRelPath)
                put(MediaStore.Video.Media.IS_PENDING, 1)
            }
            val collection = MediaStore.Video.Media.getContentUri(MediaStore.VOLUME_EXTERNAL_PRIMARY)
            val itemUri = resolver.insert(collection, values)
                ?: throw IllegalStateException("MediaStore.insert zwrócił null dla $cleanRelPath/$safeName")

            try {
                resolver.openOutputStream(itemUri)?.use { outStream ->
                    FileInputStream(sourceFile).use { inStream ->
                        inStream.copyTo(outStream, bufferSize = 64 * 1024)
                    }
                    outStream.flush()
                } ?: throw IllegalStateException("Nie udało się otworzyć strumienia zapisu MediaStore")

                val publishValues = ContentValues().apply {
                    put(MediaStore.Video.Media.IS_PENDING, 0)
                }
                resolver.update(itemUri, publishValues, null, null)
            } catch (e: Exception) {
                try {
                    resolver.delete(itemUri, null, null)
                } catch (_: Exception) {}
                throw e
            }

            var resolvedPath = "/storage/emulated/0/$cleanRelPath/$safeName"
            try {
                resolver.query(
                    itemUri,
                    arrayOf(MediaStore.Video.Media.DATA),
                    null,
                    null,
                    null
                )?.use { cursor ->
                    if (cursor.moveToFirst()) {
                        val idx = cursor.getColumnIndex(MediaStore.Video.Media.DATA)
                        if (idx >= 0) {
                            val dataPath = cursor.getString(idx)
                            if (!dataPath.isNullOrBlank()) resolvedPath = dataPath
                        }
                    }
                }
            } catch (_: Exception) {}

            if (deleteSource) {
                try {
                    sourceFile.delete()
                } catch (_: Exception) {}
            }

            return mapOf(
                "uri" to itemUri.toString(),
                "filePath" to resolvedPath,
                "relativePath" to "$cleanRelPath/$safeName",
                "fileSizeBytes" to fileSize
            )
        } else {
            val moviesRoot = Environment.getExternalStoragePublicDirectory(Environment.DIRECTORY_MOVIES)
            val subPart = if (cleanRelPath.startsWith("Movies/")) {
                cleanRelPath.removePrefix("Movies/")
            } else {
                cleanRelPath
            }
            val targetDir = if (subPart.isNotEmpty()) File(moviesRoot, subPart) else moviesRoot
            if (!targetDir.exists()) targetDir.mkdirs()
            val destFile = File(targetDir, safeName)
            sourceFile.copyTo(destFile, overwrite = true)
            if (deleteSource) {
                try {
                    sourceFile.delete()
                } catch (_: Exception) {}
            }
            MediaScannerConnection.scanFile(
                applicationContext,
                arrayOf(destFile.absolutePath),
                arrayOf("video/mp4"),
                null
            )
            return mapOf(
                "uri" to Uri.fromFile(destFile).toString(),
                "filePath" to destFile.absolutePath,
                "relativePath" to "$cleanRelPath/$safeName",
                "fileSizeBytes" to destFile.length()
            )
        }
    }

    private fun movePublicMediaStoreVideo(
        uriStr: String,
        targetRelativePath: String,
        displayName: String
    ): Map<String, Any?> {
        val resolver = applicationContext.contentResolver
        val cleanRelPath = normalizeMediaRelativePath(targetRelativePath)
        val uri = Uri.parse(uriStr)

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q && uri.scheme == "content") {
            val updateValues = ContentValues().apply {
                put(MediaStore.Video.Media.RELATIVE_PATH, cleanRelPath)
                if (displayName.isNotEmpty()) {
                    put(MediaStore.Video.Media.DISPLAY_NAME, displayName)
                }
            }
            val updated = resolver.update(uri, updateValues, null, null)
            if (updated <= 0) {
                throw IllegalStateException("Nie udało się przenieść pliku w MediaStore do $cleanRelPath")
            }
            var resolvedPath = "/storage/emulated/0/$cleanRelPath/$displayName"
            try {
                resolver.query(uri, arrayOf(MediaStore.Video.Media.DATA), null, null, null)?.use { c ->
                    if (c.moveToFirst()) {
                        val idx = c.getColumnIndex(MediaStore.Video.Media.DATA)
                        if (idx >= 0) {
                            val p = c.getString(idx)
                            if (!p.isNullOrBlank()) resolvedPath = p
                        }
                    }
                }
            } catch (_: Exception) {}
            return mapOf(
                "uri" to uriStr,
                "filePath" to resolvedPath,
                "relativePath" to "$cleanRelPath/$displayName"
            )
        } else {
            val srcFile = File(uri.path ?: "")
            if (!srcFile.exists()) {
                throw IllegalStateException("Plik źródłowy nie istnieje: $uriStr")
            }
            return saveVideoToPublicMediaStore(
                sourceFile = srcFile,
                relativePath = cleanRelPath,
                displayName = displayName.ifEmpty { srcFile.name },
                deleteSource = true
            )
        }
    }
}
