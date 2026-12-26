package br.com.mapasjw.cartas

import android.app.Activity
import android.content.ActivityNotFoundException
import android.content.Intent
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Matrix
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.provider.MediaStore
import android.provider.Settings
import androidx.core.content.FileProvider
import com.google.android.gms.common.moduleinstall.InstallStatusListener
import com.google.android.gms.common.moduleinstall.ModuleInstall
import com.google.android.gms.common.moduleinstall.ModuleInstallRequest
import com.google.android.gms.common.moduleinstall.ModuleInstallStatusUpdate.InstallState
import com.google.mlkit.common.MlKitException
import com.google.mlkit.vision.barcode.common.Barcode
import com.google.mlkit.vision.codescanner.GmsBarcodeScannerOptions
import com.google.mlkit.vision.codescanner.GmsBarcodeScanning
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import java.io.File
import java.io.InputStream

/**
 * Canal `br.com.mapasjw.cartas/photo_qr`: escolher foto, tirar foto e ler o QR
 * do cartão com o leitor do Google Play Services, que não pede a permissão da
 * câmera. Sem ele, `openCamera` abre a câmera do aparelho.
 * As fotos voltam reduzidas (até 1600 px no lado maior) em JPEG.
 */
class PhotoAndQrChannel(private val activity: Activity) {
    private var pendingResult: MethodChannel.Result? = null
    private var pendingCameraFile: File? = null
    private val scanner by lazy {
        GmsBarcodeScanning.getClient(
            activity,
            GmsBarcodeScannerOptions.Builder()
                .setBarcodeFormats(Barcode.FORMAT_QR_CODE)
                .enableAutoZoom()
                .build(),
        )
    }

    fun register(messenger: BinaryMessenger) {
        MethodChannel(messenger, CHANNEL).setMethodCallHandler { call, result ->
            onCall(call, result)
        }
        try {
            // O leitor é baixado pelo Play Services quando for boa hora, para já
            // estar pronto na rua. Se não der, prepareScanner baixa no toque.
            ModuleInstall.getClient(activity).deferredInstall(scanner)
        } catch (_: Exception) {
            // Aparelho sem Play Services: a câmera do aparelho lê o QR.
        }
    }

    private fun onCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "pickPhoto" -> pickPhoto(result)
            "takePhoto" -> takePhoto(result)
            "prepareScanner" -> prepareScanner(result)
            "scanQr" -> scanQr(result)
            "openCamera" -> openCamera(result)
            "openSettings" -> {
                try {
                    val intent = Intent(
                        Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                        Uri.fromParts("package", activity.packageName, null),
                    )
                    activity.startActivity(intent)
                } catch (_: Exception) {
                    // Sem tela de ajustes: nada a fazer.
                }
                result.success(true)
            }
            else -> result.notImplemented()
        }
    }

    private fun begin(result: MethodChannel.Result): Boolean {
        if (pendingResult != null) {
            result.error("busy", "Já existe uma janela aberta.", null)
            return false
        }
        pendingResult = result
        return true
    }

    private fun finish(value: Any?) {
        val result = pendingResult ?: return
        pendingResult = null
        result.success(value)
    }

    private fun fail(code: String, message: String) {
        val result = pendingResult ?: return
        pendingResult = null
        result.error(code, message, null)
    }

    private fun pickPhoto(result: MethodChannel.Result) {
        if (!begin(result)) return
        val intent = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            Intent(MediaStore.ACTION_PICK_IMAGES)
        } else {
            Intent(Intent.ACTION_GET_CONTENT).apply {
                addCategory(Intent.CATEGORY_OPENABLE)
                type = "image/*"
            }
        }
        try {
            activity.startActivityForResult(intent, PICK_REQUEST)
        } catch (_: ActivityNotFoundException) {
            fail("photo_unavailable", "Não foi possível abrir as fotos.")
        }
    }

    private fun takePhoto(result: MethodChannel.Result) {
        if (!begin(result)) return
        try {
            val directory = File(activity.cacheDir, "shared").apply { mkdirs() }
            val file = File.createTempFile("foto_", ".jpg", directory)
            pendingCameraFile = file
            val uri = FileProvider.getUriForFile(
                activity,
                "${activity.packageName}.fileprovider",
                file,
            )
            val intent = Intent(MediaStore.ACTION_IMAGE_CAPTURE).apply {
                putExtra(MediaStore.EXTRA_OUTPUT, uri)
                addFlags(Intent.FLAG_GRANT_WRITE_URI_PERMISSION or Intent.FLAG_GRANT_READ_URI_PERMISSION)
            }
            activity.startActivityForResult(intent, CAMERA_REQUEST)
        } catch (_: ActivityNotFoundException) {
            pendingCameraFile = null
            fail("camera_unavailable", "Este aparelho não tem um aplicativo de câmera.")
        } catch (_: Exception) {
            pendingCameraFile = null
            fail("photo_unavailable", "Não foi possível abrir a câmera.")
        }
    }

    /**
     * Responde true quando o leitor já pode abrir, baixando-o se for a primeira
     * vez, e false quando este aparelho não consegue tê-lo agora.
     */
    private fun prepareScanner(result: MethodChannel.Result) {
        val clock = Handler(Looper.getMainLooper())
        var answered = false
        fun answer(ready: Boolean) = activity.runOnUiThread {
            if (!answered) {
                answered = true
                clock.removeCallbacksAndMessages(null)
                result.success(ready)
            }
        }
        try {
            val modules = ModuleInstall.getClient(activity)
            val listener = InstallStatusListener { update ->
                when (update.installState) {
                    InstallState.STATE_COMPLETED -> answer(true)
                    InstallState.STATE_FAILED, InstallState.STATE_CANCELED -> answer(false)
                }
            }
            clock.postDelayed({
                modules.unregisterListener(listener)
                answer(false)
            }, SCANNER_DOWNLOAD_LIMIT_MS)
            modules.installModules(
                ModuleInstallRequest.newBuilder().addApi(scanner).setListener(listener).build(),
            )
                .addOnSuccessListener { if (it.areModulesAlreadyInstalled()) answer(true) }
                .addOnFailureListener { answer(false) }
        } catch (_: Exception) {
            answer(false)
        }
    }

    private fun scanQr(result: MethodChannel.Result) {
        if (!begin(result)) return
        try {
            scanner.startScan()
                .addOnSuccessListener { finish(it.rawValue) }
                .addOnCanceledListener { finish(null) }
                .addOnFailureListener { error ->
                    if ((error as? MlKitException)?.errorCode == MlKitException.CODE_SCANNER_CANCELLED) {
                        finish(null)
                    } else {
                        fail("scanner_unavailable", SCANNER_UNAVAILABLE)
                    }
                }
        } catch (_: Exception) {
            fail("scanner_unavailable", SCANNER_UNAVAILABLE)
        }
    }

    /** Reserva para quando o leitor não abre: a câmera do aparelho lê e mostra o link. */
    private fun openCamera(result: MethodChannel.Result) {
        try {
            activity.startActivity(Intent(MediaStore.INTENT_ACTION_STILL_IMAGE_CAMERA))
            result.success(true)
        } catch (_: ActivityNotFoundException) {
            result.error("camera_unavailable", "Este aparelho não tem um aplicativo de câmera.", null)
        }
    }

    /** Repassa o resultado das telas abertas por este canal. Devolve true se era dele. */
    fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?): Boolean {
        if (requestCode != PICK_REQUEST && requestCode != CAMERA_REQUEST) return false
        val cameraFile = pendingCameraFile
        pendingCameraFile = null
        if (resultCode != Activity.RESULT_OK) {
            cameraFile?.delete()
            finish(null)
            return true
        }
        val picked: Uri? = if (requestCode == PICK_REQUEST) data?.data else null
        if (requestCode == PICK_REQUEST && picked == null) {
            finish(null)
            return true
        }
        Thread {
            try {
                val bytes = if (requestCode == PICK_REQUEST) {
                    reduce { activity.contentResolver.openInputStream(picked!!) }
                } else {
                    reduce { cameraFile?.inputStream() }
                }
                activity.runOnUiThread {
                    finish(mapOf("fileName" to "foto.jpg", "bytes" to bytes))
                }
            } catch (_: Exception) {
                activity.runOnUiThread {
                    fail("photo_read_failed", "Não foi possível ler a foto.")
                }
            } finally {
                cameraFile?.delete()
            }
        }.start()
        return true
    }

    private fun reduce(open: () -> InputStream?): ByteArray {
        val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        (open() ?: throw IllegalStateException("sem foto")).use {
            BitmapFactory.decodeStream(it, null, bounds)
        }
        if (bounds.outWidth <= 0 || bounds.outHeight <= 0) throw IllegalStateException("foto inválida")

        var sample = 1
        while (maxOf(bounds.outWidth, bounds.outHeight) / (sample * 2) >= MAX_SIDE) sample *= 2
        val decodeOptions = BitmapFactory.Options().apply { inSampleSize = sample }
        var bitmap = (open() ?: throw IllegalStateException("sem foto")).use {
            BitmapFactory.decodeStream(it, null, decodeOptions)
        } ?: throw IllegalStateException("foto inválida")

        val orientation = (open() ?: throw IllegalStateException("sem foto")).use {
            android.media.ExifInterface(it).getAttributeInt(
                android.media.ExifInterface.TAG_ORIENTATION,
                android.media.ExifInterface.ORIENTATION_NORMAL,
            )
        }
        val matrix = Matrix()
        when (orientation) {
            android.media.ExifInterface.ORIENTATION_ROTATE_90 -> matrix.postRotate(90f)
            android.media.ExifInterface.ORIENTATION_ROTATE_180 -> matrix.postRotate(180f)
            android.media.ExifInterface.ORIENTATION_ROTATE_270 -> matrix.postRotate(270f)
            android.media.ExifInterface.ORIENTATION_FLIP_HORIZONTAL -> matrix.postScale(-1f, 1f)
            android.media.ExifInterface.ORIENTATION_FLIP_VERTICAL -> matrix.postScale(1f, -1f)
        }
        val longest = maxOf(bitmap.width, bitmap.height)
        if (longest > MAX_SIDE) {
            val ratio = MAX_SIDE.toFloat() / longest
            matrix.postScale(ratio, ratio)
        }
        if (!matrix.isIdentity) {
            val transformed = Bitmap.createBitmap(bitmap, 0, 0, bitmap.width, bitmap.height, matrix, true)
            if (transformed !== bitmap) bitmap.recycle()
            bitmap = transformed
        }
        val output = ByteArrayOutputStream()
        bitmap.compress(Bitmap.CompressFormat.JPEG, 85, output)
        bitmap.recycle()
        return output.toByteArray()
    }

    companion object {
        const val CHANNEL = "br.com.mapasjw.cartas/photo_qr"
        private const val PICK_REQUEST = 8311
        private const val CAMERA_REQUEST = 8312
        private const val MAX_SIDE = 1600
        private const val SCANNER_DOWNLOAD_LIMIT_MS = 60_000L
        private const val SCANNER_UNAVAILABLE = "O leitor de QR não abriu neste aparelho."
    }
}
