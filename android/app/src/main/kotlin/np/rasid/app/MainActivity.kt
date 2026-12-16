package np.rasid.app

import android.content.ContentResolver
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.view.WindowManager
import androidx.core.content.pm.ShortcutInfoCompat
import androidx.core.content.pm.ShortcutManagerCompat
import androidx.core.graphics.drawable.IconCompat
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.IOException
import java.io.InputStream
import java.io.OutputStream
import java.util.concurrent.Executors

private const val MAX_SHARED_BYTES = 25L * 1024 * 1024
private const val SHARE_SHORTCUT_ID = "add_to_rasid" // never reuse for anything else
private const val PIN_SHORTCUT_ID = "pinned_add_bill"
private const val SHARE_CATEGORY = "np.rasid.app.category.BILL_IMAGE"
private const val ACTION_ADD_BILL = "np.rasid.app.ADD_BILL"

class MainActivity : FlutterFragmentActivity() {
    private val worker = Executors.newSingleThreadExecutor()
    private var shareChannel: MethodChannel? = null

    // Only the intent that started this process: a recreated activity must not replay an old share.
    private var launchIntent: Intent? = null
    private var launchAction: String? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        if (savedInstanceState == null) {
            launchIntent = intent
            launchAction = intent?.action
        }
        super.onCreate(savedInstanceState)
        publishShareShortcut(force = false)
        noteShortcutUse(intent)
    }

    override fun onDestroy() {
        worker.shutdown()
        super.onDestroy()
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        noteShortcutUse(intent)
        if (intent.action == ACTION_ADD_BILL) {
            shareChannel?.invokeMethod("openAdd", null)
        }
        copyShared(intent) { paths ->
            if (paths.isNotEmpty()) {
                shareChannel?.invokeMethod("shared", paths)
            }
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val messenger = flutterEngine.dartExecutor.binaryMessenger
        shareChannel = MethodChannel(messenger, "rasid/share").also { channel ->
            channel.setMethodCallHandler { call, result ->
                when (call.method) {
                    "getInitialShared" -> {
                        val first = launchIntent
                        launchIntent = null
                        copyShared(first) { result.success(it) }
                    }
                    "getLaunchAction" -> {
                        result.success(if (launchAction == ACTION_ADD_BILL) "add" else null)
                        launchAction = null
                    }
                    "reportUsed" -> {
                        publishShareShortcut(force = true)
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }
        }
        MethodChannel(messenger, "rasid/pin")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "supported" -> result.success(
                        runCatching { ShortcutManagerCompat.isRequestPinShortcutSupported(this) }.getOrDefault(false),
                    )
                    "request" -> result.success(
                        runCatching { ShortcutManagerCompat.requestPinShortcut(this, pinnedShortcut(), null) }
                            .getOrDefault(false),
                    )
                    else -> result.notImplemented()
                }
            }
        MethodChannel(messenger, "rasid/secure")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "set" -> {
                        if (call.arguments as Boolean) {
                            window.setFlags(
                                WindowManager.LayoutParams.FLAG_SECURE,
                                WindowManager.LayoutParams.FLAG_SECURE,
                            )
                        } else {
                            window.clearFlags(WindowManager.LayoutParams.FLAG_SECURE)
                        }
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }
    }

    private fun shareShortcut(): ShortcutInfoCompat =
        ShortcutInfoCompat.Builder(this, SHARE_SHORTCUT_ID)
            .setShortLabel(getString(R.string.share_shortcut_short))
            .setLongLabel(getString(R.string.share_shortcut_long))
            .setIcon(IconCompat.createWithResource(this, R.drawable.ic_shortcut_add))
            .setIntent(Intent(this, MainActivity::class.java).setAction(ACTION_ADD_BILL))
            .setCategories(setOf(SHARE_CATEGORY))
            .setLongLived(true)
            .setRank(0)
            .build()

    private fun pinnedShortcut(): ShortcutInfoCompat =
        ShortcutInfoCompat.Builder(this, PIN_SHORTCUT_ID)
            .setShortLabel(getString(R.string.shortcut_add_short))
            .setLongLabel(getString(R.string.shortcut_add_long))
            .setIcon(IconCompat.createWithResource(this, R.drawable.ic_shortcut_add))
            .setIntent(Intent(this, MainActivity::class.java).setAction(ACTION_ADD_BILL))
            .build()

    // A shortcut failure must never break sharing. Pushed once when missing; [force] re-pushes as
    // the usage signal Android's share ranking looks at.
    private fun publishShareShortcut(force: Boolean) {
        runCatching {
            if (ShortcutManagerCompat.isRateLimitingActive(this)) return
            val present = ShortcutManagerCompat.getDynamicShortcuts(this).any { it.id == SHARE_SHORTCUT_ID }
            if (!present || force) ShortcutManagerCompat.pushDynamicShortcut(this, shareShortcut())
        }
    }

    private fun noteShortcutUse(intent: Intent?) {
        val id = intent?.getStringExtra(ShortcutManagerCompat.EXTRA_SHORTCUT_ID) ?: return
        runCatching { ShortcutManagerCompat.reportShortcutUsed(this, id) }
    }

    /** Copies every image stream of a share intent into the app cache off the main thread. */
    private fun copyShared(intent: Intent?, done: (List<String>) -> Unit) {
        val isShare = intent != null &&
            (intent.action == Intent.ACTION_SEND || intent.action == Intent.ACTION_SEND_MULTIPLE) &&
            intent.type?.startsWith("image/") == true
        if (!isShare) {
            done(emptyList())
            return
        }
        worker.execute {
            val paths = copyAll(intent!!)
            runOnUiThread { done(paths) }
        }
    }

    // A sender that does not grant read access, or has gone away, must never crash Rasid: such a
    // stream is skipped and the rest of the share still arrives. Only content:// streams that
    // declare an image type are copied (a file:// URI would open Rasid's own private files), and
    // a stream over MAX_SHARED_BYTES is dropped instead of filling the cache.
    private fun copyAll(intent: Intent): List<String> {
        val dir = File(cacheDir, "share").apply { mkdirs() }
        return streamUris(intent).mapIndexedNotNull { i, uri ->
            if (uri.scheme != ContentResolver.SCHEME_CONTENT) return@mapIndexedNotNull null
            val type = runCatching { contentResolver.getType(uri) }.getOrNull()
            if (type?.startsWith("image/") != true) return@mapIndexedNotNull null
            val ext = when (type) {
                "image/png" -> "png"
                "image/webp" -> "webp"
                else -> "jpg"
            }
            val out = File(dir, "${System.nanoTime()}_$i.$ext")
            try {
                val input = contentResolver.openInputStream(uri) ?: return@mapIndexedNotNull null
                input.use { source -> out.outputStream().use { copyCapped(source, it) } }
                out.path
            } catch (e: Exception) {
                out.delete()
                null
            }
        }
    }

    private fun copyCapped(source: InputStream, sink: OutputStream) {
        val buffer = ByteArray(64 * 1024)
        var total = 0L
        while (true) {
            val n = source.read(buffer)
            if (n < 0) return
            total += n
            if (total > MAX_SHARED_BYTES) throw IOException("shared file is too large")
            sink.write(buffer, 0, n)
        }
    }

    @Suppress("DEPRECATION")
    private fun streamUris(intent: Intent): Set<Uri> {
        val found = LinkedHashSet<Uri>()
        runCatching {
            if (intent.action == Intent.ACTION_SEND_MULTIPLE) {
                val list = if (Build.VERSION.SDK_INT >= 33) {
                    intent.getParcelableArrayListExtra(Intent.EXTRA_STREAM, Uri::class.java)
                } else {
                    intent.getParcelableArrayListExtra<Uri>(Intent.EXTRA_STREAM)
                }
                list?.let(found::addAll)
            } else {
                val one = if (Build.VERSION.SDK_INT >= 33) {
                    intent.getParcelableExtra(Intent.EXTRA_STREAM, Uri::class.java)
                } else {
                    intent.getParcelableExtra<Uri>(Intent.EXTRA_STREAM)
                }
                one?.let(found::add)
            }
        }
        val clip = intent.clipData
        if (clip != null) {
            for (i in 0 until clip.itemCount) {
                clip.getItemAt(i).uri?.let(found::add)
            }
        }
        return found
    }
}
