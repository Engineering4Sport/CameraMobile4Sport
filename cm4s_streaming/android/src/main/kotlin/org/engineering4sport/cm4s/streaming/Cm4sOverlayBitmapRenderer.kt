package org.engineering4sport.cm4s.streaming

import android.graphics.Bitmap
import android.graphics.Color
import java.util.concurrent.atomic.AtomicBoolean

/**
 * SPI interface implemented by domain-specific sport apps (e.g., VolleyLive, SoccerLive)
 * to render custom scoreboard bitmaps into the hardware OpenGL ES stream pipeline
 * without coupling `cm4s_streaming` to any specific sport.
 */
interface Cm4sOverlayBitmapRenderer {
    val overlayWidth: Int
    val overlayHeight: Int

    /**
     * Updates renderer state from a generic key-value payload.
     * @return true if the payload changed visual state and requires OpenGL re-upload.
     */
    fun updatePayload(payload: Map<String, Any?>): Boolean

    /**
     * Updates the visual theme style id.
     * @return true if the style changed.
     */
    fun updateStyle(styleId: String): Boolean

    /**
     * Redraws the backing Canvas ONLY if state changed and returns an immutable Bitmap copy
     * safe for RootEncoder's TextureLoader (which recycles passed Bitmaps after GL upload).
     */
    fun renderAndSnapshotIfDirty(): Bitmap?

    /**
     * Forces a fresh render and returns an immutable Bitmap snapshot for initial GL binding.
     */
    fun forceRenderAndSnapshot(): Bitmap
}

fun interface Cm4sOverlayBitmapRendererFactory {
    fun create(frameWidth: Int, frameHeight: Int): Cm4sOverlayBitmapRenderer
}

/**
 * Minimal transparent fallback renderer used when no domain-specific renderer is registered.
 */
class DefaultNoOpOverlayBitmapRenderer(
    frameWidth: Int = 1920,
    frameHeight: Int = 1080
) : Cm4sOverlayBitmapRenderer {
    override val overlayWidth: Int = if (frameHeight > frameWidth) 180 else 240
    override val overlayHeight: Int = 48

    private val bitmap: Bitmap = Bitmap.createBitmap(
        overlayWidth,
        overlayHeight,
        Bitmap.Config.ARGB_8888
    ).apply { eraseColor(Color.TRANSPARENT) }

    private val isDirty = AtomicBoolean(true)

    override fun updatePayload(payload: Map<String, Any?>): Boolean = false

    override fun updateStyle(styleId: String): Boolean = false

    @Synchronized
    override fun renderAndSnapshotIfDirty(): Bitmap? {
        if (!isDirty.compareAndSet(true, false)) return null
        return bitmap.copy(Bitmap.Config.ARGB_8888, false)
    }

    @Synchronized
    override fun forceRenderAndSnapshot(): Bitmap {
        isDirty.set(false)
        return bitmap.copy(Bitmap.Config.ARGB_8888, false)
    }
}

/**
 * Central Android runtime registry configured by the host sport application
 * (e.g. VolleyLive MainActivity) before FlutterEngine plugin registration.
 */
object Cm4sStreamingRegistry {
    @Volatile
    var channelNamespace: String = "com.goshawk.volleylive"
        private set

    @Volatile
    var defaultKeepAliveTitle: String = "CameraMobile4Sport — Transmisja aktywna"
        private set

    @Volatile
    var defaultKeepAliveSubtitle: String = "Utrzymywanie ciągłości transmisji i sterowania P2P"
        private set

    @Volatile
    var defaultStorageRelativePath: String = "Movies/CameraMobile4Sport/mecze"
        private set

    @Volatile
    var overlayRendererFactory: Cm4sOverlayBitmapRendererFactory =
        Cm4sOverlayBitmapRendererFactory { w, h -> DefaultNoOpOverlayBitmapRenderer(w, h) }
        private set

    fun configure(
        channelNamespace: String? = null,
        defaultKeepAliveTitle: String? = null,
        defaultKeepAliveSubtitle: String? = null,
        defaultStorageRelativePath: String? = null,
        overlayRendererFactory: Cm4sOverlayBitmapRendererFactory? = null
    ) {
        if (!channelNamespace.isNullOrBlank()) {
            this.channelNamespace = channelNamespace.trim()
        }
        if (!defaultKeepAliveTitle.isNullOrBlank()) {
            this.defaultKeepAliveTitle = defaultKeepAliveTitle.trim()
        }
        if (!defaultKeepAliveSubtitle.isNullOrBlank()) {
            this.defaultKeepAliveSubtitle = defaultKeepAliveSubtitle.trim()
        }
        if (!defaultStorageRelativePath.isNullOrBlank()) {
            this.defaultStorageRelativePath = defaultStorageRelativePath.trim()
        }
        if (overlayRendererFactory != null) {
            this.overlayRendererFactory = overlayRendererFactory
        }
    }
}
