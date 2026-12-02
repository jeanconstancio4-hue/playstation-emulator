package app.ps1core

import android.view.Surface

/** Ponte JNI com o frontend libretro (libps1frontend.so). */
object Ps1Native {
    @Volatile private var loaded = false
    @Synchronized
    fun ensureLoaded(): Boolean {
        if (loaded) return true
        return try {
            System.loadLibrary("ps1frontend")
            loaded = true
            true
        } catch (e: UnsatisfiedLinkError) {
            false
        }
    }
    external fun probe(nativeLibDir: String): Array<String>?
    external fun init(systemDir: String, saveDir: String, nativeLibDir: String)
    external fun setSurface(surface: Surface?)
    external fun loadGame(path: String): Boolean
    external fun videoInfo(): DoubleArray
    external fun captureFrame(): IntArray?
    external fun start()
    external fun pause()
    external fun setInput(mask: Int)
    external fun saveState(path: String): Boolean
    external fun loadState(path: String): Boolean
    external fun stop()
    external fun lastError(): String
}
