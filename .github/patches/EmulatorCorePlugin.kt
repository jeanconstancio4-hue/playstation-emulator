package app.ps1core

import android.content.Context
import android.graphics.Bitmap
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.view.Surface
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import io.flutter.view.TextureRegistry
import java.io.File
import java.util.concurrent.CountDownLatch
import java.util.concurrent.Executors
import java.util.concurrent.atomic.AtomicReference

/** Canal `playstation_emulator/core`: liga o Dart ao frontend libretro nativo. */
class EmulatorCorePlugin : FlutterPlugin, MethodChannel.MethodCallHandler {
    companion object {
        const val CHANNEL = "playstation_emulator/core"
    }

    private lateinit var channel: MethodChannel
    private lateinit var context: Context
    private lateinit var textures: TextureRegistry
    private val worker = Executors.newSingleThreadExecutor()
    // Sempre aponta explicitamente para a thread principal do Android.
    private val mainHandler = Handler(Looper.getMainLooper())

    private val nativeDir: String get() = context.applicationInfo.nativeLibraryDir

    private var entry: TextureRegistry.SurfaceTextureEntry? = null
    private var surface: Surface? = null
    private var activeGamePath: String? = null

    private fun stateFile(path: String, slot: Int): File {
        require(slot in 1..5) { "slot deve estar entre 1 e 5" }
        val key = Integer.toHexString(path.hashCode())
        val dir = File(context.filesDir, "states").apply { mkdirs() }
        // O slot 1 mantém o nome antigo para preservar o save único da versão anterior.
        return File(dir, if (slot == 1) "$key.state" else "${key}_slot$slot.state")
    }

    private fun saveImageFile(path: String, slot: Int): File {
        val key = Integer.toHexString(path.hashCode())
        val dir = File(context.filesDir, "states").apply { mkdirs() }
        return File(dir, "${key}_slot${slot}.png")
    }

    private fun captureSaveImage(path: String, slot: Int) {
        val frame = Ps1Native.captureFrame() ?: return
        if (frame.size < 3) return
        val width = frame[0]
        val height = frame[1]
        if (width <= 0 || height <= 0 || frame.size != 2 + width * height) return
        val argb = IntArray(width * height)
        for (i in argb.indices) {
            val pixel = frame[i + 2] and 0xffff
            val r5 = (pixel shr 11) and 0x1f
            val g6 = (pixel shr 5) and 0x3f
            val b5 = pixel and 0x1f
            val r = (r5 * 255 + 15) / 31
            val g = (g6 * 255 + 31) / 63
            val b = (b5 * 255 + 15) / 31
            argb[i] = (0xff shl 24) or (r shl 16) or (g shl 8) or b
        }
        val bitmap = Bitmap.createBitmap(width, height, Bitmap.Config.RGB_565)
        try {
            bitmap.setPixels(argb, 0, width, 0, 0, width, height)
            saveImageFile(path, slot).outputStream().use { stream ->
                bitmap.compress(Bitmap.CompressFormat.PNG, 100, stream)
            }
        } finally {
            bitmap.recycle()
        }
    }

    private fun exitKey(path: String) = "exit_${Integer.toHexString(path.hashCode())}"

    override fun onAttachedToEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        context = binding.applicationContext
        textures = binding.textureRegistry
        channel = MethodChannel(binding.binaryMessenger, CHANNEL)
        channel.setMethodCallHandler(this)
    }

    override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        channel.setMethodCallHandler(null)
        worker.execute { releaseSession() }
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        worker.execute {
            try {
                handle(call, result)
            } catch (e: Throwable) {
                mainHandler.post { result.error("CORE_ERROR", e.message, null) }
            }
        }
    }

    /**
     * TextureRegistry pertence ao embedding Flutter e deve ser acessado na
     * thread principal. Chamá-lo a partir do executor de trabalho pode gerar
     * "Can't create handler inside thread ... that has not called Looper.prepare()".
     */
    private fun <T> onMainThread(action: () -> T): T {
        if (Looper.myLooper() == Looper.getMainLooper()) return action()

        val latch = CountDownLatch(1)
        val value = AtomicReference<T>()
        val failure = AtomicReference<Throwable>()
        mainHandler.post {
            try {
                value.set(action())
            } catch (t: Throwable) {
                failure.set(t)
            } finally {
                latch.countDown()
            }
        }
        latch.await()
        failure.get()?.let { throw it }
        return value.get()
    }

    private fun ok(result: MethodChannel.Result, value: Any?) {
        mainHandler.post { result.success(value) }
    }

    private fun fail(result: MethodChannel.Result, code: String, msg: String?) {
        mainHandler.post { result.error(code, msg, null) }
    }

    private fun handle(call: MethodCall, result: MethodChannel.Result) {
        val available = Ps1Native.ensureLoaded()
        when (call.method) {
            "getCoreInfo" -> {
                val p = if (available) Ps1Native.probe(nativeDir) else null
                ok(result, mapOf(
                    "available" to (p != null),
                    "name" to p?.getOrNull(0),
                    "version" to p?.getOrNull(1),
                    "validExtensions" to p?.getOrNull(2),
                    "abi" to Build.SUPPORTED_ABIS.firstOrNull(),
                ))
            }
            "loadGame" -> {
                val path = call.argument<String>("path")
                if (path == null) return fail(result, "BAD_ARGS", "path ausente")
                if (!available || Ps1Native.probe(nativeDir) == null) {
                    return fail(result, "CORE_NOT_AVAILABLE", "libps1core.so não encontrada.")
                }
                releaseSession()
                val system = File(context.filesDir, "system").apply { mkdirs() }
                val saves = File(context.filesDir, "saves").apply { mkdirs() }
                Ps1Native.init(system.absolutePath, saves.absolutePath, nativeDir)

                // A criação do registro de textura é feita na main thread.
                val e = onMainThread { textures.createSurfaceTexture() }
                val s = Surface(e.surfaceTexture())
                entry = e
                surface = s
                Ps1Native.setSurface(s)
                if (!Ps1Native.loadGame(path)) {
                    val msg = Ps1Native.lastError()
                    releaseSession()
                    return fail(result, "LOAD_FAILED", msg)
                }
                activeGamePath = path
                val v = Ps1Native.videoInfo()
                ok(result, mapOf(
                    "textureId" to e.id(),
                    "width" to v[0].toInt(),
                    "height" to v[1].toInt(),
                    "aspectRatio" to v[2],
                ))
            }
            "start" -> { Ps1Native.start(); ok(result, null) }
            "pause" -> { Ps1Native.pause(); ok(result, null) }
            "setInput" -> {
                val mask = call.argument<Number>("mask")?.toInt() ?: 0
                Ps1Native.setInput(mask)
                ok(result, null)
            }
            "saveState" -> {
                val path = call.argument<String>("path") ?: return fail(result, "BAD_ARGS", "path ausente")
                val slot = call.argument<Int>("slot") ?: 1
                if (!Ps1Native.saveState(stateFile(path, slot).absolutePath)) return fail(result, "SAVE_FAILED", "O núcleo não conseguiu salvar o estado.")
                captureSaveImage(path, slot)
                ok(result, null)
            }
            "loadState" -> {
                val path = call.argument<String>("path") ?: return fail(result, "BAD_ARGS", "path ausente")
                val slot = call.argument<Int>("slot") ?: 1
                val file = stateFile(path, slot)
                if (!file.exists()) return fail(result, "NO_SAVE", "Ainda não existe um save para este jogo.")
                if (!Ps1Native.loadState(file.absolutePath)) return fail(result, "LOAD_STATE_FAILED", "Não foi possível carregar o save.")
                ok(result, null)
            }
            "hasSave" -> {
                val path = call.argument<String>("path") ?: return fail(result, "BAD_ARGS", "path ausente")
                val slot = call.argument<Int>("slot") ?: 1
                ok(result, stateFile(path, slot).exists())
            }
            "getSaveImage" -> {
                val path = call.argument<String>("path") ?: return fail(result, "BAD_ARGS", "path ausente")
                val slot = call.argument<Int>("slot") ?: 1
                val image = saveImageFile(path, slot)
                ok(result, if (image.exists()) image.absolutePath else null)
            }
            "deleteSave" -> {
                val path = call.argument<String>("path") ?: return fail(result, "BAD_ARGS", "path ausente")
                val slot = call.argument<Int>("slot") ?: 1
                val file = stateFile(path, slot)
                if (file.exists() && !file.delete()) return fail(result, "DELETE_FAILED", "Não foi possível apagar o save.")
                saveImageFile(path, slot).delete()
                ok(result, null)
            }
            "getLastExit" -> {
                val path = call.argument<String>("path") ?: return fail(result, "BAD_ARGS", "path ausente")
                val value = context.getSharedPreferences("game_sessions", Context.MODE_PRIVATE).getLong(exitKey(path), 0L)
                ok(result, value)
            }
            "stop" -> { releaseSession(); ok(result, null) }
            else -> mainHandler.post { result.notImplemented() }
        }
    }

    private fun releaseSession() {
        activeGamePath?.let { path ->
            context.getSharedPreferences("game_sessions", Context.MODE_PRIVATE)
                .edit().putLong(exitKey(path), System.currentTimeMillis()).apply()
        }
        activeGamePath = null
        if (Ps1Native.ensureLoaded()) {
            Ps1Native.stop()
            Ps1Native.setSurface(null)
        }
        val oldSurface = surface
        val oldEntry = entry
        surface = null
        entry = null
        onMainThread {
            oldSurface?.release()
            oldEntry?.release()
        }
    }
}
