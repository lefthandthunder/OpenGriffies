package website.chillboyzclub.fagbook

import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import org.json.JSONArray
import org.json.JSONObject
import java.net.HttpURLConnection
import java.net.URL
import java.net.URLEncoder
import java.time.OffsetDateTime
import java.util.Date

class ApiError(val status: Int, override val message: String) : Exception(message)

data class HttpResult(val status: Int, val body: String, val headerFields: Map<String, List<String>>) {
    fun header(name: String): String? =
        headerFields.entries.firstOrNull { it.key.equals(name, ignoreCase = true) }?.value?.firstOrNull()

    fun json(): JSONObject? = try {
        JSONObject(body)
    } catch (e: Exception) {
        null
    }

    /** Cloudflare answers with an HTML page instead of JSON when it refuses a request. */
    val looksBlocked: Boolean
        get() {
            val s = body.take(600).trim().lowercase()
            return s.startsWith("<") || s.contains("cloudflare")
        }

    /** Cookies set by this response, by name. */
    fun cookies(): Map<String, String> {
        val out = LinkedHashMap<String, String>()
        for ((k, list) in headerFields) {
            if (!k.equals("Set-Cookie", ignoreCase = true)) continue
            for (raw in list) {
                raw.split(";").forEachIndexed { index, part ->
                    val clean = part.trim()
                    if (index > 0 && !clean.contains("=")) return@forEachIndexed
                    val idx = clean.indexOf('=')
                    if (idx <= 0) return@forEachIndexed
                    val name = clean.substring(0, idx).trim()
                    val value = clean.substring(idx + 1).trim()
                    if (name.isNotEmpty()) out[name] = value
                }
            }
        }
        return out
    }
}

object HTTP {
    suspend fun send(
        method: String,
        url: String,
        headers: List<Pair<String, String>>,
        body: ByteArray? = null,
        service: String,
    ): HttpResult = withContext(Dispatchers.IO) {
        var conn: HttpURLConnection? = null
        try {
            conn = URL(url).openConnection() as HttpURLConnection
            conn.requestMethod = method
            conn.instanceFollowRedirects = false
            conn.connectTimeout = 25000
            conn.readTimeout = 25000
            conn.useCaches = false
            for ((k, v) in headers) conn.setRequestProperty(k, v)
            if (body != null) {
                conn.doOutput = true
                conn.setFixedLengthStreamingMode(body.size)
                conn.outputStream.use { it.write(body) }
            }
            val status = conn.responseCode
            val stream = if (status in 200..299) conn.inputStream else conn.errorStream
            val text = stream?.use { it.readBytes().toString(Charsets.UTF_8) } ?: ""
            HttpResult(status, text, conn.headerFields ?: emptyMap())
        } catch (e: ApiError) {
            throw e
        } catch (e: Exception) {
            throw ApiError(502, "Could not reach $service.")
        } finally {
            conn?.disconnect()
        }
    }

    /** GET raw bytes, for photos and other binary files. */
    suspend fun getBytes(url: String, headers: List<Pair<String, String>>, service: String): Pair<Int, ByteArray> = withContext(Dispatchers.IO) {
        var conn: HttpURLConnection? = null
        try {
            conn = URL(url).openConnection() as HttpURLConnection
            conn.requestMethod = "GET"
            conn.instanceFollowRedirects = true
            conn.connectTimeout = 25000
            conn.readTimeout = 30000
            conn.useCaches = false
            for ((k, v) in headers) conn.setRequestProperty(k, v)
            val status = conn.responseCode
            val stream = if (status in 200..299) conn.inputStream else conn.errorStream
            val bytes = stream?.use { it.readBytes() } ?: ByteArray(0)
            status to bytes
        } catch (e: Exception) {
            throw ApiError(502, "Could not reach $service.")
        } finally {
            conn?.disconnect()
        }
    }

    fun url(base: String, path: String, query: List<Pair<String, String>> = emptyList()): String {
        if (query.isEmpty()) return base + path
        val sb = StringBuilder(base + path)
        sb.append(if (base.contains("?")) "&" else "?")
        sb.append(query.joinToString("&") { "${enc(it.first)}=${enc(it.second)}" })
        return sb.toString()
    }

    private fun enc(v: String): String = URLEncoder.encode(v, "UTF-8").replace("+", "%20")
}

// MARK: Loose JSON reading, like the iOS app's JSON.swift

fun JSONObject.obj(key: String): JSONObject? = optJSONObject(key)
fun JSONObject.arr(key: String): JSONArray = optJSONArray(key) ?: JSONArray()

fun JSONObject.objs(key: String): List<JSONObject> {
    val a = optJSONArray(key) ?: return emptyList()
    val out = ArrayList<JSONObject>(a.length())
    for (i in 0 until a.length()) a.optJSONObject(i)?.let { out.add(it) }
    return out
}

fun JSONObject.str(key: String): String? = if (opt(key) is String) optString(key) else null

fun JSONObject.num(key: String): Double? = JSONValue.number(opt(key))

/** An id that may arrive as a number or a digit string. */
fun JSONObject.digits(key: String): String? {
    val v = opt(key)
    if (v is Boolean || v == null || v == JSONObject.NULL) return null
    if (v is Number) return v.toLong().toString()
    if (v is String && v.isNotEmpty() && v.all { it in '0'..'9' }) return v
    return null
}

fun JSONObject.raw(key: String): Any? = opt(key)?.takeIf { it != JSONObject.NULL }

fun JSONObject.strList(key: String): List<String> {
    val a = optJSONArray(key) ?: return emptyList()
    val out = ArrayList<String>()
    for (i in 0 until a.length()) {
        val v = a.opt(i)
        if (v is String) out.add(v) else if (v is JSONObject) {
            out.addAll(listOfNotNull(v.str("mediaHash")))
        }
    }
    return out
}

fun JSONObject.bool(key: String): Boolean = opt(key) as? Boolean ?: false

object JSONValue {
    fun number(value: Any?): Double? = when (value) {
        null, JSONObject.NULL, is Boolean -> null
        is Number -> value.toDouble()
        is String -> value.trim().toDoubleOrNull()
        else -> null
    }

    fun bounded(value: Any?, lo: Double, hi: Double): Double? {
        val n = number(value) ?: return null
        return if (n >= lo && n <= hi) n else null
    }

    fun age(value: Any?): Int? = bounded(value, 18.0, 120.0)?.toInt()
}

object Dates {
    /** ISO text or an epoch in seconds or milliseconds. */
    fun parse(value: Any?): Date? {
        when (value) {
            is Number -> {
                var n = value.toDouble()
                if (n <= 0) return null
                if (n < 10_000_000_000) n *= 1000
                return Date(n.toLong())
            }
            is String -> {
                val text = value.trim()
                if (text.isEmpty()) return null
                if (text.all { it in '0'..'9' }) return parse(text.toLong())
                return try {
                    Date.from(OffsetDateTime.parse(text).toInstant())
                } catch (e: Exception) {
                    null
                }
            }
            else -> return null
        }
    }
}

object IDs {
    /** A Sniffies object id: 24 lowercase hex characters. */
    fun isSniffies(value: String?): Boolean =
        value != null && value.length == 24 && value.all { it in '0'..'9' || it in 'a'..'f' }

    /** A Grindr conversation id: "<profileId>:<profileId>". */
    fun isGrindrConversation(value: String?): Boolean {
        if (value == null) return false
        val parts = value.split(":")
        return parts.size == 2 && parts.all { p -> p.isNotEmpty() && p.all { it in '0'..'9' } }
    }

    fun isGrindrHash(value: String?): Boolean =
        value != null && value.length in 6..128 && value.all { it.isAsciiLetterOrDigit() || it == '_' || it == '-' }

    fun isFileName(value: String?): Boolean =
        value != null && value.length in 1..96 &&
            value.all { it.isAsciiLetterOrDigit() || it == '.' || it == '_' || it == '-' }

    fun Char.isAsciiLetterOrDigit(): Boolean = this.code < 128 && (this in 'a'..'z' || this in 'A'..'Z' || this in '0'..'9')
}

object Geohash {
    private const val alphabet = "0123456789bcdefghjkmnpqrstuvwxyz"

    /** 12-character geohash, the precision Grindr's location call takes. */
    fun encode(lat: Double, lng: Double, length: Int = 12): String {
        var latLo = -90.0
        var latHi = 90.0
        var lngLo = -180.0
        var lngHi = 180.0
        val bits = intArrayOf(16, 8, 4, 2, 1)
        var even = true
        var bit = 0
        var chunk = 0
        val out = StringBuilder()
        while (out.length < length) {
            if (even) {
                val mid = (lngLo + lngHi) / 2
                if (lng >= mid) { chunk = chunk or bits[bit]; lngLo = mid } else lngHi = mid
            } else {
                val mid = (latLo + latHi) / 2
                if (lat >= mid) { chunk = chunk or bits[bit]; latLo = mid } else latHi = mid
            }
            even = !even
            if (bit < 4) bit++ else {
                out.append(alphabet[chunk])
                bit = 0
                chunk = 0
            }
        }
        return out.toString()
    }

    fun isValid(value: String?): Boolean =
        value != null && value.length == 12 && value.all { alphabet.contains(it) }

    /** Grindr locks an account when its location is set inside the UK. */
    fun inUK(lat: Double, lng: Double): Boolean = lat in 49.5..61.0 && lng in -8.5..2.0
}

data class LatLng(val lat: Double, val lng: Double)
