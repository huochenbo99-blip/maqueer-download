package com.hcb.henau_app

import android.content.Context
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import android.util.Base64
import java.security.KeyStore
import java.security.SecureRandom
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec
import javax.crypto.spec.SecretKeySpec

/**
 * 本机凭证存储（教务账号密码、校园卡密码）。
 *
 * 一级：Android Keystore 生成 AES-256/GCM 密钥，密文存应用私有 SharedPreferences。
 * 二级：Keystore 不可用（例如鸿蒙的 Android 兼容层）时，自动降级为
 *      「应用私有目录内的随机 AES 密钥 + AES/GCM 加密」。
 *
 * 注意：降级模式的密钥和密文同在应用私有目录，只相当于混淆，不等同于
 * 系统级安全存储；仅在系统安全存储不可用时启用，隐私政策中已如实说明。
 */
class SecureStore(context: Context) {
    private val prefs =
        context.applicationContext.getSharedPreferences("maqueer_secure", Context.MODE_PRIVATE)
    private val random = SecureRandom()

    companion object {
        private const val KEYSTORE = "AndroidKeyStore"
        private const val KEY_ALIAS = "maqueer_cred_v1"
        private const val PREF_FALLBACK_KEY = "__fallback_key"
        private const val PREFIX_KEYSTORE = "v1k:"
        private const val PREFIX_FALLBACK = "v1f:"
        private const val IV_LEN = 12
        private const val TAG_BITS = 128
        private const val CIPHER = "AES/GCM/NoPadding"
        const val MODE_SYSTEM = "system"
        const val MODE_APP_ENCRYPTED = "appEncrypted"
    }

    /** 写入凭证，返回实际使用的存储模式（system / appEncrypted）。 */
    @Synchronized
    fun write(key: String, value: String): String {
        try {
            prefs.edit().putString(key, PREFIX_KEYSTORE + encryptWithKeyStore(value)).commit()
            return MODE_SYSTEM
        } catch (_: Throwable) {
            // Keystore 不可用时降级到应用私有加密存储（鸿蒙走这里）。
        }
        prefs.edit().putString(key, PREFIX_FALLBACK + encryptWithFallback(value)).commit()
        return MODE_APP_ENCRYPTED
    }

    @Synchronized
    fun read(key: String): String? {
        val raw = prefs.getString(key, null) ?: return null
        return try {
            when {
                raw.startsWith(PREFIX_KEYSTORE) ->
                    decryptWithKeyStore(raw.removePrefix(PREFIX_KEYSTORE))
                raw.startsWith(PREFIX_FALLBACK) ->
                    decryptWithFallback(raw.removePrefix(PREFIX_FALLBACK))
                else -> null
            }
        } catch (_: Throwable) {
            null
        }
    }

    @Synchronized
    fun delete(key: String) {
        prefs.edit().remove(key).commit()
    }

    /** 检测当前设备的可用存储模式，不写入任何凭证。 */
    fun status(): String = try {
        keystoreKey()
        MODE_SYSTEM
    } catch (_: Throwable) {
        MODE_APP_ENCRYPTED
    }

    private fun keystoreKey(): SecretKey {
        val keyStore = KeyStore.getInstance(KEYSTORE).apply { load(null) }
        (keyStore.getEntry(KEY_ALIAS, null) as? KeyStore.SecretKeyEntry)?.let { return it.secretKey }
        val generator = KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_AES, KEYSTORE)
        generator.init(
            KeyGenParameterSpec.Builder(
                KEY_ALIAS,
                KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT,
            )
                .setBlockModes(KeyProperties.BLOCK_MODE_GCM)
                .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE)
                .setKeySize(256)
                .build()
        )
        return generator.generateKey()
    }

    private fun encryptWithKeyStore(value: String): String {
        val cipher = Cipher.getInstance(CIPHER)
        cipher.init(Cipher.ENCRYPT_MODE, keystoreKey())
        val iv = cipher.iv
        val encrypted = cipher.doFinal(value.toByteArray(Charsets.UTF_8))
        return Base64.encodeToString(iv + encrypted, Base64.NO_WRAP)
    }

    private fun decryptWithKeyStore(data: String): String? {
        val bytes = Base64.decode(data, Base64.NO_WRAP)
        if (bytes.size <= IV_LEN) return null
        val cipher = Cipher.getInstance(CIPHER)
        cipher.init(Cipher.DECRYPT_MODE, keystoreKey(), GCMParameterSpec(TAG_BITS, bytes, 0, IV_LEN))
        return String(cipher.doFinal(bytes, IV_LEN, bytes.size - IV_LEN), Charsets.UTF_8)
    }

    private fun fallbackKey(): SecretKey {
        prefs.getString(PREF_FALLBACK_KEY, null)?.let { stored ->
            val bytes = Base64.decode(stored, Base64.NO_WRAP)
            if (bytes.size == 32) return SecretKeySpec(bytes, "AES")
        }
        val bytes = ByteArray(32).also { random.nextBytes(it) }
        prefs.edit()
            .putString(PREF_FALLBACK_KEY, Base64.encodeToString(bytes, Base64.NO_WRAP))
            .commit()
        return SecretKeySpec(bytes, "AES")
    }

    private fun encryptWithFallback(value: String): String {
        val iv = ByteArray(IV_LEN).also { random.nextBytes(it) }
        val cipher = Cipher.getInstance(CIPHER)
        cipher.init(Cipher.ENCRYPT_MODE, fallbackKey(), GCMParameterSpec(TAG_BITS, iv))
        val encrypted = cipher.doFinal(value.toByteArray(Charsets.UTF_8))
        return Base64.encodeToString(iv + encrypted, Base64.NO_WRAP)
    }

    private fun decryptWithFallback(data: String): String? {
        val bytes = Base64.decode(data, Base64.NO_WRAP)
        if (bytes.size <= IV_LEN) return null
        val cipher = Cipher.getInstance(CIPHER)
        cipher.init(Cipher.DECRYPT_MODE, fallbackKey(), GCMParameterSpec(TAG_BITS, bytes, 0, IV_LEN))
        return String(cipher.doFinal(bytes, IV_LEN, bytes.size - IV_LEN), Charsets.UTF_8)
    }
}
