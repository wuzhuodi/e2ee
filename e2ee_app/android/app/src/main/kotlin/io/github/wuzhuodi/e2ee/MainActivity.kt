package io.github.wuzhuodi.e2ee

import android.app.Activity
import android.content.Context
import android.content.Intent
import android.os.Build
import android.os.Bundle
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyPermanentlyInvalidatedException
import android.security.keystore.KeyProperties
import android.util.Base64
import android.view.WindowManager
import androidx.activity.result.ActivityResultLauncher
import androidx.activity.result.contract.ActivityResultContracts
import androidx.biometric.BiometricManager
import androidx.biometric.BiometricPrompt
import androidx.core.content.ContextCompat
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.FileInputStream
import java.security.KeyStore
import java.util.concurrent.ExecutorService
import java.util.concurrent.Executors
import java.util.concurrent.atomic.AtomicBoolean
import java.util.function.Consumer
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec

class MainActivity : FlutterFragmentActivity() {
    companion object {
        private const val BIO_CHANNEL = "com.example.e2ee_app/biometric_key"
        private const val SCREEN_SECURITY_CHANNEL = "io.github.wuzhuodi.e2ee/screen_security"
        private const val FILE_EXPORT_CHANNEL = "io.github.wuzhuodi.e2ee/file_export"
        private const val STATE_PENDING_EXPORT_SOURCE_PATH = "e2ee_pending_export_source_path"
        private const val FLUTTER_PREFS_NAME = "FlutterSharedPreferences"
        private const val KEY_PREVENT_SCREENSHOT = "flutter.prevent_screenshot"
        private const val KEY_PREVENT_RECORDING = "flutter.prevent_screen_recording"
        private const val ANDROID_KEYSTORE = "AndroidKeyStore"
        private const val AES_TRANSFORMATION = "AES/GCM/NoPadding"
    }

    @Volatile
    private var preventScreenshot: Boolean = true
    @Volatile
    private var preventScreenRecording: Boolean = true
    @Volatile
    private var isScreenRecordingActive: Boolean = false
    private var screenSecurityChannel: MethodChannel? = null
    private var recordingCallback: Consumer<Int>? = null
    private val exportExecutor: ExecutorService = Executors.newSingleThreadExecutor()
    @Volatile
    private var isFlutterEngineAttached: Boolean = false
    private var pendingExportResult: MethodChannel.Result? = null
    private var pendingExportSourcePath: String? = null
    private lateinit var saveFileLauncher: ActivityResultLauncher<Intent>

    private fun shouldBlockCapture(): Boolean = preventScreenshot || preventScreenRecording

    private fun loadSavedScreenSecurityPrefs() {
        val prefs = getSharedPreferences(FLUTTER_PREFS_NAME, Context.MODE_PRIVATE)
        preventScreenshot = prefs.getBoolean(KEY_PREVENT_SCREENSHOT, true)
        preventScreenRecording = prefs.getBoolean(KEY_PREVENT_RECORDING, true)
    }

    private fun applyFlagSecure() {
        runOnUiThread {
            if (shouldBlockCapture()) {
                window.addFlags(WindowManager.LayoutParams.FLAG_SECURE)
            } else {
                window.clearFlags(WindowManager.LayoutParams.FLAG_SECURE)
            }
        }
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        pendingExportSourcePath = savedInstanceState?.getString(STATE_PENDING_EXPORT_SOURCE_PATH)
        saveFileLauncher = registerForActivityResult(
            ActivityResultContracts.StartActivityForResult()
        ) { activityResult ->
            handleSaveFileActivityResult(activityResult.resultCode, activityResult.data)
        }
        // 冷启动第一时间读取持久化偏好并应用防截屏/防录屏，避免首帧闪漏
        loadSavedScreenSecurityPrefs()
        applyFlagSecure()
    }

    override fun onSaveInstanceState(outState: Bundle) {
        super.onSaveInstanceState(outState)
        val pendingPath = pendingExportSourcePath
        if (!pendingPath.isNullOrEmpty()) {
            outState.putString(STATE_PENDING_EXPORT_SOURCE_PATH, pendingPath)
        }
    }

    override fun onDestroy() {
        val pending = pendingExportResult
        pendingExportResult = null
        if (pending != null) {
            try {
                pending.error("CANCELED", "导出界面已关闭，请重试", null)
            } catch (_: Throwable) {
            }
        }
        exportExecutor.shutdownNow()
        super.onDestroy()
    }

    override fun onStart() {
        super.onStart()
        registerScreenRecordingCallbackIfSupported()
    }

    override fun onResume() {
        super.onResume()
        // 切回前台或分屏恢复后重申 FLAG_SECURE，防止部分 ROM 重置窗口标志
        applyFlagSecure()
    }

    override fun onWindowFocusChanged(hasFocus: Boolean) {
        super.onWindowFocusChanged(hasFocus)
        if (hasFocus) {
            applyFlagSecure()
        }
    }

    override fun onStop() {
        unregisterScreenRecordingCallbackIfSupported()
        super.onStop()
    }

    private fun registerScreenRecordingCallbackIfSupported() {
        if (Build.VERSION.SDK_INT < 35) return
        if (recordingCallback != null) return
        try {
            val cb = Consumer<Int> { state ->
                val isVisible = state == WindowManager.SCREEN_RECORDING_STATE_VISIBLE
                isScreenRecordingActive = isVisible
                runOnUiThread {
                    screenSecurityChannel?.invokeMethod("onScreenRecordingChanged", isVisible)
                }
            }
            val initialState = windowManager.addScreenRecordingCallback(mainExecutor, cb)
            recordingCallback = cb
            val isVisible = initialState == WindowManager.SCREEN_RECORDING_STATE_VISIBLE
            isScreenRecordingActive = isVisible
            screenSecurityChannel?.invokeMethod("onScreenRecordingChanged", isVisible)
        } catch (_: Throwable) {
        }
    }

    private fun unregisterScreenRecordingCallbackIfSupported() {
        if (Build.VERSION.SDK_INT < 35) return
        val cb = recordingCallback ?: return
        recordingCallback = null
        try {
            windowManager.removeScreenRecordingCallback(cb)
        } catch (_: Throwable) {
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        isFlutterEngineAttached = true
        val screenChannel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            SCREEN_SECURITY_CHANNEL
        )
        screenSecurityChannel = screenChannel
        screenChannel.setMethodCallHandler { call, result ->
            when (call.method) {
                "applyScreenSecurity" -> {
                    preventScreenshot = call.argument<Boolean>("preventScreenshot") ?: true
                    preventScreenRecording = call.argument<Boolean>("preventScreenRecording") ?: true
                    applyFlagSecure()
                    result.success(true)
                }
                "getScreenRecordingState" -> {
                    result.success(isScreenRecordingActive)
                }
                else -> result.notImplemented()
            }
        }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, FILE_EXPORT_CHANNEL)
            .setMethodCallHandler { call, result ->
                if (call.method != "saveFileFromPath") {
                    result.notImplemented()
                    return@setMethodCallHandler
                }
                val sourcePath = call.argument<String>("sourcePath")
                val fileName = sanitizeExportFileName(call.argument<String>("fileName"))
                val mimeType = call.argument<String>("mimeType") ?: "application/octet-stream"
                val allowedFile = resolveAllowedExportFile(sourcePath)
                if (allowedFile == null) {
                    result.error("INVALID_ARGS", "待导出的源文件不存在或不在允许的临时目录中", null)
                    return@setMethodCallHandler
                }
                if (pendingExportResult != null) {
                    result.error("BUSY", "当前已有正在进行的文件导出操作", null)
                    return@setMethodCallHandler
                }
                pendingExportResult = result
                pendingExportSourcePath = allowedFile.path
                try {
                    val intent = Intent(Intent.ACTION_CREATE_DOCUMENT).apply {
                        addCategory(Intent.CATEGORY_OPENABLE)
                        type = mimeType
                        putExtra(Intent.EXTRA_TITLE, fileName)
                    }
                    saveFileLauncher.launch(intent)
                } catch (e: Exception) {
                    pendingExportResult = null
                    pendingExportSourcePath = null
                    result.error("LAUNCH_ERROR", "无法打开系统文件保存选择器", e.message)
                }
            }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, BIO_CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "isHardwareKeySupported" -> {
                        result.success(isStrongBiometricSupported())
                    }
                    "wrapWithBiometric" -> {
                        val alias = call.argument<String>("alias")
                        val plaintextB64 = call.argument<String>("plaintext")
                        val title = call.argument<String>("title")?.takeIf { it.isNotBlank() } ?: "生物识别验证"
                        val cancelText = call.argument<String>("cancelText")?.takeIf { it.isNotBlank() } ?: "取消"
                        val reason = call.argument<String>("reason") ?: "验证身份以启用生物解锁"
                        if (alias.isNullOrEmpty() || plaintextB64.isNullOrEmpty()) {
                            result.error("INVALID_ARGS", "参数缺失", null)
                            return@setMethodCallHandler
                        }
                        wrapWithBiometric(alias, plaintextB64, title, reason, cancelText, result)
                    }
                    "unwrapWithBiometric" -> {
                        val alias = call.argument<String>("alias")
                        val ivB64 = call.argument<String>("iv")
                        val ciphertextB64 = call.argument<String>("ciphertext")
                        val title = call.argument<String>("title")?.takeIf { it.isNotBlank() } ?: "生物识别解锁"
                        val cancelText = call.argument<String>("cancelText")?.takeIf { it.isNotBlank() } ?: "改用密码"
                        val reason = call.argument<String>("reason") ?: "验证身份以解锁本地加密数据"
                        if (alias.isNullOrEmpty() || ivB64.isNullOrEmpty() || ciphertextB64.isNullOrEmpty()) {
                            result.error("INVALID_ARGS", "参数缺失", null)
                            return@setMethodCallHandler
                        }
                        unwrapWithBiometric(alias, ivB64, ciphertextB64, title, reason, cancelText, result)
                    }
                    "deleteKey" -> {
                        val alias = call.argument<String>("alias")
                        if (!alias.isNullOrEmpty()) {
                            deleteKeystoreAlias(alias)
                        }
                        result.success(true)
                    }
                    else -> result.notImplemented()
                }
            }
    }

    private fun isStrongBiometricSupported(): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.N) return false
        val bm = BiometricManager.from(this)
        return bm.canAuthenticate(BiometricManager.Authenticators.BIOMETRIC_STRONG) ==
            BiometricManager.BIOMETRIC_SUCCESS
    }

    private fun deleteKeystoreAlias(alias: String) {
        try {
            val ks = KeyStore.getInstance(ANDROID_KEYSTORE)
            ks.load(null)
            if (ks.containsAlias(alias)) {
                ks.deleteEntry(alias)
            }
        } catch (_: Exception) {
        }
    }

    private fun generateBiometricKey(alias: String): SecretKey {
        deleteKeystoreAlias(alias)
        val keyGenerator = KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_AES, ANDROID_KEYSTORE)
        val builder = KeyGenParameterSpec.Builder(
            alias,
            KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT
        )
            .setBlockModes(KeyProperties.BLOCK_MODE_GCM)
            .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE)
            .setKeySize(256)
            .setUserAuthenticationRequired(true)

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
            builder.setInvalidatedByBiometricEnrollment(true)
        }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            builder.setUserAuthenticationParameters(0, KeyProperties.AUTH_BIOMETRIC_STRONG)
        } else {
            @Suppress("DEPRECATION")
            builder.setUserAuthenticationValidityDurationSeconds(-1)
        }
        keyGenerator.init(builder.build())
        return keyGenerator.generateKey()
    }

    private fun wrapWithBiometric(
        alias: String,
        plaintextB64: String,
        title: String,
        reason: String,
        cancelText: String,
        result: MethodChannel.Result
    ) {
        if (!isStrongBiometricSupported()) {
            result.error("UNSUPPORTED", "当前设备不支持强生物识别硬件密钥", null)
            return
        }
        val plaintext = try {
            Base64.decode(plaintextB64, Base64.NO_WRAP)
        } catch (e: Exception) {
            result.error("INVALID_ARGS", "明文编码错误", null)
            return
        }

        val cipher = try {
            val key = generateBiometricKey(alias)
            Cipher.getInstance(AES_TRANSFORMATION).apply {
                init(Cipher.ENCRYPT_MODE, key)
            }
        } catch (e: Exception) {
            plaintext.fill(0)
            deleteKeystoreAlias(alias)
            result.error("KEY_ERROR", "启用生物验证失败，请稍后重试", e.message)
            return
        }

        val replied = AtomicBoolean(false)
        val promptInfo = BiometricPrompt.PromptInfo.Builder()
            .setTitle(title)
            .setSubtitle(reason)
            .setNegativeButtonText(cancelText)
            .setAllowedAuthenticators(BiometricManager.Authenticators.BIOMETRIC_STRONG)
            .build()

        val prompt = BiometricPrompt(
            this,
            ContextCompat.getMainExecutor(this),
            object : BiometricPrompt.AuthenticationCallback() {
                override fun onAuthenticationSucceeded(authResult: BiometricPrompt.AuthenticationResult) {
                    if (!replied.compareAndSet(false, true)) return
                    try {
                        val activeCipher = authResult.cryptoObject?.cipher
                            ?: throw IllegalStateException("缺少硬件加密对象")
                        val encrypted = activeCipher.doFinal(plaintext)
                        val iv = activeCipher.iv
                        plaintext.fill(0)
                        result.success(
                            mapOf(
                                "iv" to Base64.encodeToString(iv, Base64.NO_WRAP),
                                "ciphertext" to Base64.encodeToString(encrypted, Base64.NO_WRAP)
                            )
                        )
                    } catch (e: Exception) {
                        plaintext.fill(0)
                        deleteKeystoreAlias(alias)
                        result.error("CRYPTO_ERROR", "保存生物验证密钥失败，请重试", e.message)
                    }
                }

                override fun onAuthenticationError(errorCode: Int, errString: CharSequence) {
                    if (!replied.compareAndSet(false, true)) return
                    plaintext.fill(0)
                    deleteKeystoreAlias(alias)
                    result.error(mapBiometricErrorCode(errorCode), errString.toString(), null)
                }
            }
        )
        try {
            prompt.authenticate(promptInfo, BiometricPrompt.CryptoObject(cipher))
        } catch (e: Exception) {
            plaintext.fill(0)
            deleteKeystoreAlias(alias)
            if (replied.compareAndSet(false, true)) {
                result.error("KEY_ERROR", "启动生物识别验证失败，请稍后重试", e.message)
            }
        }
    }

    private fun unwrapWithBiometric(
        alias: String,
        ivB64: String,
        ciphertextB64: String,
        title: String,
        reason: String,
        cancelText: String,
        result: MethodChannel.Result
    ) {
        if (!isStrongBiometricSupported()) {
            result.error("UNSUPPORTED", "当前设备不支持强生物识别硬件密钥", null)
            return
        }
        val iv: ByteArray
        val ciphertext: ByteArray
        try {
            iv = Base64.decode(ivB64, Base64.NO_WRAP)
            ciphertext = Base64.decode(ciphertextB64, Base64.NO_WRAP)
        } catch (e: Exception) {
            result.error("INVALID_ARGS", "密文格式损坏", null)
            return
        }

        val cipher = try {
            val ks = KeyStore.getInstance(ANDROID_KEYSTORE)
            ks.load(null)
            val key = ks.getKey(alias, null) as? SecretKey
            if (key == null) {
                result.error("KEY_INVALIDATED", "硬件密钥不存在或已失效", null)
                return
            }
            Cipher.getInstance(AES_TRANSFORMATION).apply {
                init(Cipher.DECRYPT_MODE, key, GCMParameterSpec(128, iv))
            }
        } catch (e: KeyPermanentlyInvalidatedException) {
            deleteKeystoreAlias(alias)
            result.error("KEY_INVALIDATED", "检测到设备生物特征变更，硬件密钥已自动失效", null)
            return
        } catch (e: Exception) {
            result.error("CRYPTO_ERROR", "初始化生物验证密钥失败，请重试或改用主密码", null)
            return
        }

        val replied = AtomicBoolean(false)
        val promptInfo = BiometricPrompt.PromptInfo.Builder()
            .setTitle(title)
            .setSubtitle(reason)
            .setNegativeButtonText(cancelText)
            .setAllowedAuthenticators(BiometricManager.Authenticators.BIOMETRIC_STRONG)
            .build()

        val prompt = BiometricPrompt(
            this,
            ContextCompat.getMainExecutor(this),
            object : BiometricPrompt.AuthenticationCallback() {
                override fun onAuthenticationSucceeded(authResult: BiometricPrompt.AuthenticationResult) {
                    if (!replied.compareAndSet(false, true)) return
                    try {
                        val activeCipher = authResult.cryptoObject?.cipher
                            ?: throw IllegalStateException("缺少硬件加密对象")
                        val decrypted = activeCipher.doFinal(ciphertext)
                        val outB64 = Base64.encodeToString(decrypted, Base64.NO_WRAP)
                        decrypted.fill(0)
                        result.success(outB64)
                    } catch (e: Exception) {
                        result.error("CRYPTO_ERROR", "生物验证解锁失败，请重试或改用主密码", e.message)
                    }
                }

                override fun onAuthenticationError(errorCode: Int, errString: CharSequence) {
                    if (!replied.compareAndSet(false, true)) return
                    result.error(mapBiometricErrorCode(errorCode), errString.toString(), null)
                }
            }
        )
        try {
            prompt.authenticate(promptInfo, BiometricPrompt.CryptoObject(cipher))
        } catch (e: Exception) {
            if (replied.compareAndSet(false, true)) {
                result.error("AUTH_FAILED", "启动生物识别验证失败，请稍后重试", e.message)
            }
        }
    }

    private fun mapBiometricErrorCode(errorCode: Int): String {
        return when (errorCode) {
            BiometricPrompt.ERROR_USER_CANCELED,
            BiometricPrompt.ERROR_NEGATIVE_BUTTON,
            BiometricPrompt.ERROR_CANCELED -> "AUTH_CANCELED"
            BiometricPrompt.ERROR_LOCKOUT,
            BiometricPrompt.ERROR_LOCKOUT_PERMANENT -> "AUTH_LOCKOUT"
            else -> "AUTH_FAILED"
        }
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        val pending = pendingExportResult
        pendingExportResult = null
        if (pending != null) {
            try {
                pending.error("CANCELED", "导出界面已关闭，请重试", null)
            } catch (_: Throwable) {
            }
        }
        isFlutterEngineAttached = false
        screenSecurityChannel = null
        super.cleanUpFlutterEngine(flutterEngine)
    }

    private fun sanitizeExportFileName(rawName: String?): String {
        val trimmed = rawName?.trim().orEmpty()
        val base = trimmed.substringAfterLast('/').substringAfterLast('\\')
        var cleaned = base
            .replace('/', '_')
            .replace('\\', '_')
            .replace('\u0000', '_')
            .trim()
        while (cleaned.startsWith('.')) {
            cleaned = cleaned.substring(1)
        }
        if (cleaned.isEmpty()) {
            return "attachment.bin"
        }
        if (cleaned.length > 120) {
            val dotIdx = cleaned.lastIndexOf('.')
            val ext = if (dotIdx > 0 && dotIdx < cleaned.length - 1) cleaned.substring(dotIdx + 1) else ""
            if (ext.isNotEmpty() && ext.length <= 16) {
                val stem = cleaned.substring(0, dotIdx)
                val maxStem = (120 - ext.length - 1).coerceAtLeast(1)
                cleaned = stem.take(maxStem) + "." + ext
            } else {
                cleaned = cleaned.take(120)
            }
        }
        return cleaned
    }

    private fun resolveAllowedExportFile(rawPath: String?): File? {
        if (rawPath.isNullOrBlank()) return null
        return try {
            val allowedDir = File(cacheDir, "e2ee_preview").canonicalFile
            val candidate = File(rawPath).canonicalFile
            val allowedPrefix = allowedDir.path + File.separator
            if (candidate.isFile && candidate.path.startsWith(allowedPrefix)) {
                candidate
            } else {
                null
            }
        } catch (_: Exception) {
            null
        }
    }

    private fun safeReplySuccess(res: MethodChannel.Result?, value: Any?) {
        if (res == null) return
        runOnUiThread {
            if (isDestroyed || isFinishing || !isFlutterEngineAttached) return@runOnUiThread
            try {
                res.success(value)
            } catch (_: Throwable) {
            }
        }
    }

    private fun safeReplyError(
        res: MethodChannel.Result?,
        code: String,
        message: String,
        details: Any? = null
    ) {
        if (res == null) return
        runOnUiThread {
            if (isDestroyed || isFinishing || !isFlutterEngineAttached) return@runOnUiThread
            try {
                res.error(code, message, details)
            } catch (_: Throwable) {
            }
        }
    }

    private fun handleSaveFileActivityResult(resultCode: Int, data: Intent?) {
        val res = pendingExportResult
        val srcPath = pendingExportSourcePath
        pendingExportResult = null
        pendingExportSourcePath = null
        val destUri = data?.data
        if (resultCode != Activity.RESULT_OK || destUri == null) {
            if (res == null) {
                resolveAllowedExportFile(srcPath)?.delete()
            } else {
                safeReplySuccess(res, false)
            }
            return
        }
        val srcFile = resolveAllowedExportFile(srcPath)
        if (srcFile == null) {
            safeReplyError(res, "INVALID_ARGS", "待导出的临时文件不可用或路径非法")
            return
        }
        val resolver = applicationContext.contentResolver
        try {
            // 使用受管单线程执行器以 64 KiB 缓冲区流式拷贝，杜绝 50 MB 附件 OOM 与 Activity 强引用泄漏
            exportExecutor.execute {
                try {
                    val outStream = resolver.openOutputStream(destUri)
                        ?: throw IllegalStateException("无法打开目标文件输出流")
                    FileInputStream(srcFile).use { input ->
                        outStream.use { output ->
                            val buf = ByteArray(64 * 1024)
                            while (true) {
                                if (Thread.currentThread().isInterrupted) {
                                    throw InterruptedException("文件导出已中断")
                                }
                                val read = input.read(buf)
                                if (read <= 0) break
                                output.write(buf, 0, read)
                            }
                            output.flush()
                        }
                    }
                    safeReplySuccess(res, true)
                } catch (e: Exception) {
                    safeReplyError(res, "IO_ERROR", "保存文件失败", e.message)
                } finally {
                    if (res == null) {
                        try {
                            srcFile.delete()
                        } catch (_: Throwable) {
                        }
                    }
                }
            }
        } catch (e: Exception) {
            if (res == null) {
                try {
                    srcFile.delete()
                } catch (_: Throwable) {
                }
            }
            safeReplyError(res, "IO_ERROR", "无法启动文件导出任务", e.message)
        }
    }
}
