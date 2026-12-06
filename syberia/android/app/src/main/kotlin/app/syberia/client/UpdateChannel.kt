package app.syberia.client

import android.content.ActivityNotFoundException
import android.content.Context
import android.content.Intent
import androidx.core.content.FileProvider
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.IOException

/** Hands a downloaded release to the system installer, and nothing else. */
class UpdateFileProvider : FileProvider()

/**
 * Installs a release the app downloaded from GitHub over itself. Android's
 * own installer asks before it updates, and it refuses an APK signed with
 * another key, so a changed file cannot take the app's place.
 */
object UpdateChannel {
    fun register(context: Context, messenger: BinaryMessenger) {
        MethodChannel(messenger, "app.syberia.client/update").setMethodCallHandler { call, result ->
            when (call.method) {
                "supported" -> result.success(supported(context))
                "install" -> result.success(install(context, call.argument<String>("path")))
                else -> result.notImplemented()
            }
        }
    }

    /** The Preview app is an app of its own: a release would go beside it. */
    private fun supported(context: Context) = !context.packageName.endsWith(".preview")

    /** Opens the installer on [path], an APK in the cache's updates folder. */
    private fun install(context: Context, path: String?): Boolean {
        if (path == null || !supported(context)) return false
        return try {
            val folder = File(context.cacheDir, "updates").canonicalFile
            val file = File(path).canonicalFile
            if (file.parentFile != folder || !file.isFile) return false
            val uri = FileProvider.getUriForFile(context, "${context.packageName}.updates", file)
            // A task of its own: the installer stays when it replaces the app.
            val intent = Intent(Intent.ACTION_VIEW)
                .setDataAndType(uri, "application/vnd.android.package-archive")
                .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_ACTIVITY_NEW_TASK)
            context.startActivity(intent)
            true
        } catch (error: ActivityNotFoundException) {
            false
        } catch (error: IllegalArgumentException) {
            false
        } catch (error: IOException) {
            false
        } catch (error: SecurityException) {
            false
        }
    }
}
